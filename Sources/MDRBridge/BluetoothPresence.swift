import AppKit
import CMDR
import CoreBluetooth
import Foundation
import HeadphoneKit
import IOBluetooth

extension HeadsetChoice {
    func matches(model: String) -> Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(model) == .orderedSame
    }

    /// Never guess between headsets or infer a model from the shared Sony service.
    static func match(in paired: [Self], model: String, rememberedID: String?) -> Self? {
        if let rememberedID, let known = paired.first(where: { $0.id == normalizedAddress(rememberedID) }) {
            return known
        }
        let matches = paired.filter { $0.matches(model: model) }
        return matches.count == 1 ? matches.first : nil
    }
}

/// Watches whether macOS has a Bluetooth link to the headset, without ever
/// creating one on its own. IOBluetooth is only called from the main thread;
/// its callbacks come back through `BluetoothCallbackRelay`.
@MainActor
final class BluetoothPresence: LinkWatching {
    enum Event: Sendable, Equatable {
        case denied
        case notPaired([HeadsetChoice])
        case linkUp
        case linkDown
        case linkOpenFailed
        case willSleep
        case didWake(linkUp: Bool)
    }

    private static let linkOpenTimeout: Duration = .seconds(12)

    private let deviceName: String
    private let onEvent: @MainActor (Event) -> Void

    private var relay: BluetoothCallbackRelay?
    private var device: IOBluetoothDevice?
    private var authorizationPrompt: CBCentralManager?
    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotification: IOBluetoothUserNotification?
    private var isLinkUp: Bool?
    private var linkOpenTimeout: Task<Void, Never>?

    init(deviceName: String, onEvent: @escaping @MainActor (Event) -> Void) {
        self.deviceName = deviceName
        self.onEvent = onEvent
    }

    /// The Bluetooth address of this Mac, as the headset lists it.
    var thisMacAddress: String? {
        IOBluetoothHostController.default()?.addressAsString()
    }

    /// The Bluetooth address of the headset, "AA:BB:CC:DD:EE:FF".
    var headsetAddress: String? {
        device?.addressString.map(normalizedAddress)
    }

    func start() {
        guard relay == nil else { return }
        let relay = BluetoothCallbackRelay { [weak self] callback in
            self?.receive(callback)
        }
        self.relay = relay

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            relay, selector: #selector(BluetoothCallbackRelay.willSleep),
            name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(
            relay, selector: #selector(BluetoothCallbackRelay.didWake),
            name: NSWorkspace.didWakeNotification, object: nil)

        switch CBManager.authorization {
        case .allowedAlways:
            beginWatching()
        case .notDetermined:
            // Creating a central manager is what makes macOS ask the user.
            authorizationPrompt = CBCentralManager(delegate: relay, queue: .main)
        case .denied, .restricted:
            onEvent(.denied)
        @unknown default:
            onEvent(.denied)
        }
    }

    /// Asks macOS to connect the headset to this Mac. The only place that
    /// opens the Bluetooth link; called on an explicit user request only.
    func openLink() {
        guard let device, let relay else {
            onEvent(.linkOpenFailed)
            return
        }
        guard device.openConnection(relay) == kIOReturnSuccess else {
            onEvent(.linkOpenFailed)
            return
        }
        linkOpenTimeout?.cancel()
        linkOpenTimeout = Task { [weak self] in
            try? await Task.sleep(for: Self.linkOpenTimeout)
            guard !Task.isCancelled, let self else { return }
            self.linkOpenTimeout = nil
            if self.isLinkUp != true { self.onEvent(.linkOpenFailed) }
        }
    }

    /// Asks macOS right now whether the link is up. The last notification
    /// can be out of date, for instance just after the Mac wakes.
    func confirmLinkIsUp() -> Bool {
        guard let device else { return false }
        let up = device.isConnected()
        if !up {
            // Remember it, so that the next connection is reported.
            isLinkUp = false
            disconnectNotification?.unregister()
            disconnectNotification = nil
        }
        return up
    }

    /// Called when the panel opens while access is denied. macOS sends no
    /// notification when the user grants access in System Settings, and
    /// nothing was being watched, so this is the only way to notice.
    func recheckAccess() {
        guard !isWatching, CBManager.authorization == .allowedAlways else { return }
        authorizationPrompt = nil
        beginWatching()
    }

    // MARK: - Callbacks, already on the main thread

    private func receive(_ callback: BluetoothCallbackRelay.Callback) {
        switch callback {
        case .authorizationChanged:
            authorizationChanged()
        case .connected(let address):
            // The headset may have been paired after the app started.
            guard isWatching else { return }
            if device == nil || device?.isPaired() == false {
                findHeadset(selectedID: nil)
            } else if isTracked(address) {
                reportLink()
            }
        case .disconnected(let address):
            guard isTracked(address) else { return }
            // A delayed disconnect from before wake must not discard the
            // new link or its notification registration.
            guard device?.isConnected() != true else { return }
            disconnectNotification?.unregister()
            disconnectNotification = nil
            guard isLinkUp != false else { return }
            isLinkUp = false
            onEvent(.linkDown)
        case .linkOpenFinished(let address, let succeeded):
            guard isTracked(address) else { return }
            linkOpenTimeout?.cancel()
            linkOpenTimeout = nil
            if succeeded {
                reportLink()
            } else if isLinkUp != true {
                onEvent(.linkOpenFailed)
            }
        case .willSleep:
            guard isWatching, device != nil else { return }
            linkOpenTimeout?.cancel()
            linkOpenTimeout = nil
            disconnectNotification?.unregister()
            disconnectNotification = nil
            isLinkUp = nil
            onEvent(.willSleep)
        case .didWake:
            guard isWatching, let device else { return }
            let up = device.isConnected()
            isLinkUp = up
            if up { watchForDisconnect(of: device) }
            onEvent(.didWake(linkUp: up))
        }
    }

    private func authorizationChanged() {
        switch CBManager.authorization {
        case .allowedAlways:
            guard !isWatching else { return }
            authorizationPrompt = nil
            beginWatching()
        case .notDetermined:
            break
        case .denied, .restricted:
            onEvent(.denied)
        @unknown default:
            onEvent(.denied)
        }
    }

    // MARK: - Watching

    private var isWatching: Bool { connectNotification != nil }

    private func beginWatching() {
        guard let relay else { return }
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: relay,
            selector: #selector(BluetoothCallbackRelay.deviceConnected(_:device:)))
        findHeadset(selectedID: nil)
    }

    func findHeadset(selectedID: String?) {
        guard isWatching else { return }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        let entries = paired.compactMap { item -> (device: IOBluetoothDevice, choice: HeadsetChoice)? in
            guard let address = item.addressString, !address.isEmpty else { return nil }
            let id = normalizedAddress(address)
            return (item, HeadsetChoice(id: id, name: item.name ?? id))
        }
        let key = "pairedHeadset.\(deviceName)"
        let defaults = UserDefaults.standard
        disconnectNotification?.unregister()
        disconnectNotification = nil
        isLinkUp = nil
        let selected: HeadsetChoice
        if selectedID == nil, let known = HeadsetChoice.match(
            in: entries.map(\.choice), model: deviceName, rememberedID: defaults.string(forKey: key))
        {
            selected = known
        } else {
            let candidates = entries.filter { entry in
                entry.choice.matches(model: deviceName) || supportsSonyControl(entry.device)
            }.map(\.choice)
            guard let choice = candidates.first(where: { $0.id == selectedID }) else {
                device = nil
                onEvent(.notPaired(candidates))
                return
            }
            selected = choice
        }
        device = entries.first { $0.choice.id == selected.id }?.device
        defaults.set(selected.id, forKey: key)
        reportLink()
    }

    /// Only read cached service records. No discovery or connection is started.
    private func supportsSonyControl(_ device: IOBluetoothDevice) -> Bool {
        guard var bytes = UUID(uuidString: MDR_SERVICE_UUID_V2)?.uuid else { return false }
        return withUnsafeBytes(of: &bytes) { buffer in
            let uuid = IOBluetoothSDPUUID(bytes: buffer.baseAddress, length: buffer.count)
            return device.getServiceRecord(for: uuid) != nil
        }
    }

    /// Emits linkUp or linkDown when the link state actually changed.
    private func reportLink() {
        guard let device else { return }
        let up = device.isConnected()
        guard up != isLinkUp else { return }
        isLinkUp = up
        if up {
            linkOpenTimeout?.cancel()
            linkOpenTimeout = nil
            watchForDisconnect(of: device)
            onEvent(.linkUp)
        } else {
            onEvent(.linkDown)
        }
    }

    private func watchForDisconnect(of device: IOBluetoothDevice) {
        guard let relay else { return }
        disconnectNotification?.unregister()
        disconnectNotification = device.register(
            forDisconnectNotification: relay,
            selector: #selector(BluetoothCallbackRelay.deviceDisconnected(_:device:)))
    }

    private func isTracked(_ address: String?) -> Bool {
        guard let address, let tracked = headsetAddress else { return false }
        return normalizedAddress(address) == tracked
    }
}
