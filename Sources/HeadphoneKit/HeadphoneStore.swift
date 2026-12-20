import Observation

/// The single source of truth the panel observes.
@MainActor
@Observable
public final class HeadphoneStore {
    public private(set) var link: LinkState = .starting
    public private(set) var state: HeadphoneState?

    private let controller: any HeadphoneControlling

    public init(controller: any HeadphoneControlling) {
        self.controller = controller
    }

    public func start() {
        controller.onChange = { [weak self] link, state in
            self?.receive(link, state)
        }
        controller.start()
    }

    public func panelDidOpen() {
        controller.panelDidOpen()
    }

    /// Forwards an intent if it makes sense right now, and shows its expected
    /// result immediately. Intents that cannot apply are dropped.
    public func send(_ intent: HeadphoneIntent) {
        switch intent {
        case .selectHeadset(let id):
            guard case .chooseHeadset(let choices) = link, choices.contains(where: { $0.id == id }) else { return }
        case .connectToThisMac:
            guard showsConnectButton else { return }
        case .reconnect:
            guard showsReconnectButton else { return }
        case .answerAlert:
            guard link == .connected, state?.pendingAlert != nil else { return }
        default:
            guard controlsEnabled else { return }
        }
        state = state?.applying(intent)
        controller.send(intent)
    }

    /// True when the user may change settings.
    public var controlsEnabled: Bool {
        link == .connected && state != nil && state?.pendingAlert == nil
    }

    public var showsConnectButton: Bool {
        if case .notConnectedToThisMac = link { return true }
        return false
    }

    public var showsReconnectButton: Bool {
        link == .yielded
    }

    /// True when the headset cannot be reached at all; the menu bar icon is dimmed.
    public var isUnreachable: Bool {
        switch link {
        case .bluetoothDenied, .headphonesNotFound, .chooseHeadset, .notConnectedToThisMac, .failed:
            return true
        case .starting, .connecting, .connected, .yielded:
            return false
        }
    }

    /// The sentence shown at the top of the panel, or nil when connected.
    public var statusText: String? {
        switch link {
        case .starting, .connecting:
            return "Connecting..."
        case .bluetoothDenied:
            return "Bluetooth access is off for XM6Menu. Turn it on in System Settings > Privacy & Security > Bluetooth."
        case .headphonesNotFound:
            return "No WH-1000XM6 is paired with this Mac."
        case .chooseHeadset:
            return "Which of these paired devices is your WH-1000XM6?"
        case .notConnectedToThisMac(let reason):
            return reason ?? "Not connected to this Mac"
        case .yielded:
            return "Another device took control of the headphones."
        case .failed(let message):
            return "Connection problem: \(message). Retrying..."
        case .connected:
            return nil
        }
    }

    private func receive(_ newLink: LinkState, _ newState: HeadphoneState?) {
        link = newLink
        if let newState {
            state = newState
        } else if newLink != .yielded && newLink != .connecting {
            // Keep the last known reading while we wait to get the session
            // back; drop it once the headset is really gone.
            state = nil
        }
    }
}
