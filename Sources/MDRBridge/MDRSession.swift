import CMDR
import Foundation
import HeadphoneKit

/// One control session with the headset: the RFCOMM channel plus libmdr's
/// headphones object.
///
/// libmdr gives no thread-safety guarantee and only advances when polled, so
/// everything here runs on one private serial queue, driven by a timer.
/// This is the only type that calls `mdrHeadphones*`.
final class MDRSession: ControlSession, @unchecked Sendable {
    enum Update: Sendable, Equatable {
        /// Initialization and the first sync are done; the state is complete.
        case ready(HeadphoneState)
        case changed(HeadphoneState)
        case failed(String)
        /// A command that disconnects the headset was successfully staged.
        case closureRequested
        /// The headset closed the channel: another device took control, or
        /// the headset is going away.
        case closedByHeadset
    }

    private enum Phase {
        case idle
        case connecting(deadline: Date)
        case initializing(deadline: Date)
        case awaitingFirstSync(deadline: Date)
        case running
    }

    private static let tickInterval: DispatchTimeInterval = .milliseconds(30)
    private static let connectTimeout: TimeInterval = 15
    private static let initTimeout: TimeInterval = 20
    private static let firstSyncTimeout: TimeInterval = 10
    private static let maxEventsPerTick = 32

    private let queue = DispatchQueue(label: "xm6menu.mdr")
    private let onUpdate: @Sendable (_ token: Int, _ update: Update) -> Void

    // Everything below is confined to `queue`.
    private var token = 0
    private var thisMacAddress: String?
    private var phase = Phase.idle
    private var backend: OpaquePointer?
    private var conn: UnsafeMutablePointer<MDRConnection>?
    private var headphones: OpaquePointer?
    private var timer: DispatchSourceTimer?
    private var pendingSync = MDR_HEADPHONES_SYNC_NONE
    private var lastState: HeadphoneState?
    private var alertIdentifier: String?
    private var republish = RepublishSchedule()

    /// - Parameter onUpdate: called on the session's private queue. `token`
    ///   is the one passed to `open`, so the receiver can drop updates from a
    ///   session it has already closed.
    init(onUpdate: @escaping @Sendable (_ token: Int, _ update: Update) -> Void) {
        self.onUpdate = onUpdate
    }

    // MARK: - Commands (callable from any thread)

    /// Opens the control channel to an already connected headset. This never
    /// opens the Bluetooth link itself: the caller checks that it is up.
    /// `thisMacAddress` lets the session mark this Mac in the device list.
    func open(macAddress: String, thisMacAddress: String?, token: Int) {
        queue.async {
            self.closeOnQueue()
            self.token = token
            self.thisMacAddress = thisMacAddress
            self.startConnecting(to: macAddress)
        }
    }

    /// Idempotent.
    func close() {
        queue.async { self.closeOnQueue() }
    }

    func apply(_ intent: HeadphoneIntent) {
        queue.async { self.applyOnQueue(intent) }
    }

    /// Pulls the values the headset does not push by itself, such as battery.
    func refresh() {
        queue.async {
            guard case .running = self.phase else { return }
            self.pendingSync |= MDR_HEADPHONES_SYNC_DEFAULT
        }
    }

    // MARK: - Lifecycle

    private func startConnecting(to macAddress: String) {
        guard let backend = mdrConnectionMacOSCreate(), let conn = mdrConnectionMacOSGet(backend) else {
            onUpdate(token, .failed("Bluetooth backend unavailable"))
            return
        }
        self.backend = backend
        self.conn = conn

        let result = mdrConnectionConnect(conn, macAddress, MDR_SERVICE_UUID_V2)
        guard result == mdrOK || result == mdrInProgress else {
            fail(backendError() ?? resultName(result))
            return
        }
        phase = .connecting(deadline: Date().addingTimeInterval(Self.connectTimeout))

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.tickInterval, repeating: Self.tickInterval)
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
    }

    private func closeOnQueue() {
        timer?.cancel()
        timer = nil
        if let headphones { mdrHeadphonesDestroy(headphones) }
        headphones = nil
        if let conn { mdrConnectionDisconnect(conn) }
        conn = nil
        if let backend { mdrConnectionMacOSDestroy(backend) }
        backend = nil
        phase = .idle
        pendingSync = MDR_HEADPHONES_SYNC_NONE
        lastState = nil
        alertIdentifier = nil
        republish.reset()
    }

    private func fail(_ message: String) {
        let token = self.token
        closeOnQueue()
        onUpdate(token, .failed(message))
    }

    /// The channel dropped. If the headset closed it, say so: the caller then
    /// yields instead of retrying.
    private func handleDrop() {
        let backendMessage = backendError()
        let libraryMessage = headphones.flatMap { nonEmpty(text($0, MDR_TEXT_LAST_ERROR)) }
        let token = self.token
        closeOnQueue()
        if let backendMessage, backendMessage.lowercased().contains("closed by remote") {
            onUpdate(token, .closedByHeadset)
        } else {
            onUpdate(token, .failed(backendMessage ?? libraryMessage ?? "Connection lost"))
        }
    }

    // MARK: - Polling

    private func tick() {
        switch phase {
        case .idle:
            return
        case .connecting(let deadline):
            tickConnecting(deadline: deadline)
        case .initializing, .awaitingFirstSync, .running:
            tickSession()
        }
    }

    private func tickConnecting(deadline: Date) {
        guard let conn else { return }
        let result = mdrConnectionPoll(conn, 0)
        if result == mdrOK {
            var created: OpaquePointer?
            guard mdrHeadphonesCreate(MDR_ABI_VERSION, conn, MDR_PROTOCOL_V2, &created) == mdrOK, let created else {
                fail("Could not start the headphone session")
                return
            }
            headphones = created
            guard mdrHeadphonesRequestInit(created, MDR_HEADPHONES_INIT_DEFAULT) == mdrOK else {
                fail("Could not initialize the headphone session")
                return
            }
            phase = .initializing(deadline: Date().addingTimeInterval(Self.initTimeout))
        } else if result == mdrInProgress || result == mdrTimeout {
            if Date() >= deadline { fail("Timed out opening the control channel") }
        } else {
            handleDrop()
        }
    }

    private func tickSession() {
        guard let headphones else { return }

        var sawEvent = false
        for _ in 0..<Self.maxEventsPerTick {
            var event = MDR_EVENT_NONE
            guard mdrHeadphonesPoll(headphones, &event) == mdrOK else {
                handleDrop()
                return
            }
            if event == MDR_EVENT_NONE { break }
            sawEvent = true
            handle(event, headphones)
        }

        // Same order as the reference client: staged writes first, then syncs.
        if mdrHeadphonesIsReady(headphones) == MDR_TRUE {
            if mdrHeadphonesIsDirty(headphones) == MDR_TRUE {
                guard mdrHeadphonesRequestCommit(headphones) == mdrOK else {
                    handleDrop()
                    return
                }
            } else if pendingSync != MDR_HEADPHONES_SYNC_NONE {
                let flags = pendingSync
                pendingSync = MDR_HEADPHONES_SYNC_NONE
                guard mdrHeadphonesRequestSync(headphones, flags) == mdrOK else {
                    handleDrop()
                    return
                }
            }
        }

        switch phase {
        case .initializing(let deadline):
            if Date() >= deadline { fail("Timed out initializing the headphones") }
        case .awaitingFirstSync(let deadline):
            // The battery is only known after the first sync; do not wait for
            // it forever.
            if Date() >= deadline { becomeReady(headphones) }
        case .running:
            let isSettled = mdrHeadphonesIsReady(headphones) == MDR_TRUE
                && mdrHeadphonesIsDirty(headphones) != MDR_TRUE
            if isSettled, republish.takeIfDue(at: Date()) {
                // After a write, report the real state even if it looks
                // unchanged: the panel may be showing a value the headset
                // never took.
                publish(headphones)
            } else if sawEvent {
                publishIfChanged(headphones)
            }
        case .idle, .connecting:
            break
        }
    }

    private func handle(_ event: MDREvent, _ headphones: OpaquePointer) {
        switch event {
        case MDR_EVENT_INITIALIZE_COMPLETE:
            pendingSync = MDR_HEADPHONES_SYNC_DEFAULT
            phase = .awaitingFirstSync(deadline: Date().addingTimeInterval(Self.firstSyncTimeout))
        case MDR_EVENT_NEED_SYNC:
            var flags = MDR_HEADPHONES_SYNC_NONE
            if mdrHeadphonesGetSync(headphones, &flags) == mdrOK { pendingSync |= flags }
        case MDR_EVENT_SYNC_COMPLETE:
            if case .awaitingFirstSync = phase { becomeReady(headphones) }
        case MDR_EVENT_ALERT:
            alertIdentifier = text(headphones, MDR_TEXT_LAST_ALERT)
        default:
            break
        }
    }

    private func becomeReady(_ headphones: OpaquePointer) {
        phase = .running
        let state = readState(headphones)
        lastState = state
        onUpdate(token, .ready(state))
    }

    private func publishIfChanged(_ headphones: OpaquePointer) {
        let state = readState(headphones)
        guard state != lastState else { return }
        lastState = state
        onUpdate(token, .changed(state))
    }

    private func publish(_ headphones: OpaquePointer) {
        let state = readState(headphones)
        lastState = state
        onUpdate(token, .changed(state))
    }

    // MARK: - Reading the headset state

    private func readState(_ h: OpaquePointer) -> HeadphoneState {
        var batteries = [MDRBattery](repeating: MDRBattery(), count: 4)
        var batteryCount = UInt32(batteries.count)
        let batteryOK = mdrHeadphonesGetBatteries(h, &batteries, &batteryCount) == mdrOK
        let battery = batterySummary(batteryOK ? Array(batteries.prefix(Int(min(batteryCount, 4)))) : [])

        return HeadphoneState(
            modelName: nonEmpty(text(h, MDR_TEXT_MODEL_NAME)) ?? "Headphones",
            batteryPercent: battery.percent,
            isCharging: battery.isCharging,
            noise: readNoise(h),
            listening: readListening(h),
            equalizer: readEqualizer(h),
            devices: readDevices(h),
            connection: readConnection(h),
            canPowerOff: has(h, MDR_FEATURE_SHUTDOWN),
            pendingAlert: alertIdentifier.map(alertMessage(forIdentifier:))
        )
    }

    private func readNoise(_ h: OpaquePointer) -> NoiseControl? {
        guard has(h, MDR_FEATURE_NOISE_CANCELLING) || has(h, MDR_FEATURE_AMBIENT_SOUND) else { return nil }
        var noise = MDRNoiseControl()
        guard mdrHeadphonesGetNoiseControl(h, MDR_PROPERTY_CURRENT, &noise) == mdrOK else { return nil }
        return NoiseControl(
            mode: NoiseMode(mdr: noise.mode),
            ambientLevel: Int(noise.ambient_level),
            ambientRange: ambientRange(h),
            autoAmbient: has(h, MDR_FEATURE_ADAPTIVE_AMBIENT_SOUND) ? noise.adaptive_ambient == MDR_TRUE : nil
        )
    }

    private func ambientRange(_ h: OpaquePointer) -> ClosedRange<Int> {
        let minimum = value(h, MDR_VALUE_AMBIENT_LEVEL_MIN) ?? 1
        let maximum = max(value(h, MDR_VALUE_AMBIENT_LEVEL_MAX) ?? 20, minimum)
        return minimum...maximum
    }

    private func readListening(_ h: OpaquePointer) -> Listening? {
        guard has(h, MDR_FEATURE_LISTENING_MODE) else { return nil }
        var listening = MDRListening()
        guard mdrHeadphonesGetListening(h, MDR_PROPERTY_CURRENT, &listening) == mdrOK else { return nil }

        let offered: [(ListeningMode, MDRFeature?)] = [
            (.standard, nil),
            (.backgroundMusic, MDR_FEATURE_LISTENING_BACKGROUND_MUSIC),
            (.cinema, MDR_FEATURE_LISTENING_CINEMA),
            (.voiceBoost, MDR_FEATURE_LISTENING_VOICE_BOOST),
            (.soundLeakageReduction, MDR_FEATURE_LISTENING_SOUND_LEAKAGE_REDUCTION),
        ]
        let options: [ListeningOption] = offered.compactMap { mode, feature in
            if let feature, !has(h, feature) { return nil }
            var status = MDRListeningStatus()
            let known = mdrHeadphonesGetListeningStatus(h, mode.mdr, &status) == mdrOK
            return ListeningOption(mode: mode, isAvailable: known && status.available == MDR_TRUE)
        }
        return Listening(mode: ListeningMode(mdr: listening.mode), options: options)
    }

    private func readEqualizer(_ h: OpaquePointer) -> Equalizer? {
        guard has(h, MDR_FEATURE_EQUALIZER) else { return nil }
        var equalizer = MDREqualizer()
        guard mdrHeadphonesGetEqualizer(h, MDR_PROPERTY_CURRENT, &equalizer) == mdrOK else { return nil }

        var presetIDs = [MDREqualizerPreset](repeating: 0, count: 64)
        var presetCount = UInt32(presetIDs.count)
        if mdrHeadphonesGetEqualizerPresets(h, &presetIDs, &presetCount) != mdrOK { presetCount = 0 }
        var presets = presetIDs.prefix(Int(min(presetCount, 64))).map { EQPreset(id: $0, name: presetName($0)) }
        if presets.isEmpty { presets = [EQPreset(id: equalizer.preset, name: presetName(equalizer.preset))] }

        var bands = [Int32](repeating: 0, count: 16)
        var bandCount = UInt32(bands.count)
        if mdrHeadphonesGetEqualizerBands(h, MDR_PROPERTY_CURRENT, &bands, &bandCount) != mdrOK { bandCount = 0 }
        let count = Int(min(bandCount, 16))

        let minimum = value(h, MDR_VALUE_EQUALIZER_BAND_MIN, index: equalizer.band_count) ?? -10
        let maximum = max(value(h, MDR_VALUE_EQUALIZER_BAND_MAX, index: equalizer.band_count) ?? 10, minimum)
        return Equalizer(
            presetID: equalizer.preset,
            presets: presets,
            bands: bands.prefix(count).map(Int.init),
            bandFrequenciesHz: (0..<count).map { value(h, MDR_VALUE_EQUALIZER_BAND_FREQUENCY, index: UInt32($0)) ?? 0 },
            bandRange: minimum...maximum,
            isAdjustable: equalizer.available == MDR_TRUE && isAdjustablePreset(equalizer.preset)
        )
    }

    private func readDevices(_ h: OpaquePointer) -> [PairedDevice]? {
        guard has(h, MDR_FEATURE_PAIRED_DEVICE_MANAGEMENT) else { return nil }
        var devices = [MDRPairedDevice](repeating: MDRPairedDevice(), count: 16)
        var count = UInt32(devices.count)
        guard mdrHeadphonesGetPairedDevices(h, &devices, &count) == mdrOK else { return nil }
        return devices.prefix(Int(min(count, 16))).map { pairedDevice(from: $0, thisMacAddress: thisMacAddress) }
    }

    private func readConnection(_ h: OpaquePointer) -> ConnectionSetting? {
        guard has(h, MDR_FEATURE_CONNECTION_MODE) else { return nil }
        var mode = MDRConnectionMode()
        guard mdrHeadphonesGetConnectionMode(h, MDR_PROPERTY_CURRENT, &mode) == mdrOK else { return nil }
        return ConnectionSetting(priority: ConnectionPriority(mdr: mode.audio_priority))
    }

    // MARK: - Writing

    /// Stages a change; the next tick commits it. Whatever the outcome, the
    /// real state is reported again afterwards (see `RepublishSchedule`).
    private func applyOnQueue(_ intent: HeadphoneIntent) {
        guard case .running = phase, let h = headphones else { return }
        let alert = alertIdentifier
        if stage(intent, h) {
            if expectsDisconnect(after: intent, alert: alert) {
                onUpdate(token, .closureRequested)
            }
            republish.writeStaged(at: Date())
        } else {
            republish.writeRejected()
        }
    }

    /// Each write starts from the headset's desired values so that fields
    /// this app does not expose are left as they are. Returns false when the
    /// library refused the change.
    private func stage(_ intent: HeadphoneIntent, _ h: OpaquePointer) -> Bool {
        switch intent {
        case .setNoiseMode(let mode):
            let range = ambientRange(h)
            return updateNoise(h) { noise in
                noise.mode = mode.mdr
                if mode == .ambient {
                    noise.ambient_level = ambientLevelForAmbientMode(current: noise.ambient_level, range: range)
                }
            }
        case .setAmbientLevel(let level):
            return updateNoise(h) { $0.ambient_level = UInt32(max(level, 0)) }
        case .setAutoAmbient(let isOn):
            return updateNoise(h) { $0.adaptive_ambient = isOn ? MDR_TRUE : MDR_FALSE }
        case .setListeningMode(let mode):
            var listening = MDRListening()
            guard mdrHeadphonesGetListening(h, MDR_PROPERTY_DESIRED, &listening) == mdrOK else { return false }
            listening.mode = mode.mdr
            return mdrHeadphonesSetListening(h, &listening) == mdrOK
        case .setEqualizerPreset(let id):
            return mdrHeadphonesSetEqualizerPreset(h, id) == mdrOK
        case .setEqualizerBands(let bands):
            let values = bands.map(Int32.init)
            return mdrHeadphonesSetEqualizerBands(h, values, UInt32(values.count)) == mdrOK
        case .connectDevice(let address):
            return stageDeviceAction(h, MDR_PAIRED_DEVICE_CONNECT, address)
        case .disconnectDevice(let address):
            return stageDeviceAction(h, MDR_PAIRED_DEVICE_DISCONNECT, address)
        case .switchPlayback(let address):
            return stageDeviceAction(h, MDR_PAIRED_DEVICE_SELECT_PLAYBACK, address)
        case .setConnectionPriority(let priority):
            var mode = MDRConnectionMode()
            guard mdrHeadphonesGetConnectionMode(h, MDR_PROPERTY_DESIRED, &mode) == mdrOK else { return false }
            mode.audio_priority = priority.mdr
            return mdrHeadphonesSetConnectionMode(h, &mode) == mdrOK
        case .answerAlert(let accept):
            guard alertIdentifier != nil else { return false }
            let action = accept ? MDR_ALERT_ACTION_POSITIVE : MDR_ALERT_ACTION_NEGATIVE
            guard mdrHeadphonesSetAlertResponse(h, action) == mdrOK else { return false }
            alertIdentifier = nil
            publishIfChanged(h)
            return true
        case .powerOff:
            var power = MDRPower()
            guard mdrHeadphonesGetPower(h, MDR_PROPERTY_DESIRED, &power) == mdrOK else { return false }
            power.shutdown_requested = MDR_TRUE
            return mdrHeadphonesSetPower(h, &power) == mdrOK
        case .selectHeadset, .connectToThisMac, .reconnect:
            return true  // Handled by the controller: they are about the link, not the session.
        }
    }

    private func updateNoise(_ h: OpaquePointer, _ change: (inout MDRNoiseControl) -> Void) -> Bool {
        var noise = MDRNoiseControl()
        guard mdrHeadphonesGetNoiseControl(h, MDR_PROPERTY_DESIRED, &noise) == mdrOK else { return false }
        change(&noise)
        return mdrHeadphonesSetNoiseControl(h, &noise) == mdrOK
    }

    private func stageDeviceAction(_ h: OpaquePointer, _ command: MDRPairedDeviceCommand, _ address: String) -> Bool {
        address.withCString { pointer in
            var action = MDRPairedDeviceAction()
            action.command = command
            action.device_id = pointer
            action.device_id_size = UInt32(strlen(pointer))
            return mdrHeadphonesSetPairedDevice(h, &action) == mdrOK
        }
    }

    // MARK: - Small helpers over the C API

    private func has(_ h: OpaquePointer, _ feature: MDRFeature) -> Bool {
        var availability = MDR_AVAILABILITY_UNKNOWN
        return mdrHeadphonesGetFeature(h, feature, &availability) == mdrOK && availability == MDR_AVAILABILITY_AVAILABLE
    }

    private func value(_ h: OpaquePointer, _ key: MDRValue, index: UInt32 = 0) -> Int? {
        var out: Int32 = 0
        return mdrHeadphonesGetValue(h, key, index, &out) == mdrOK ? Int(out) : nil
    }

    private func text(_ h: OpaquePointer, _ key: MDRText, index: UInt32 = 0) -> String {
        var buffer = [CChar](repeating: 0, count: 512)
        var size = UInt32(buffer.count)
        guard mdrHeadphonesGetText(h, key, index, &buffer, &size) == mdrOK else { return "" }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private func backendError() -> String? {
        guard let conn else { return nil }
        return nonEmpty(String(cString: mdrConnectionGetLastError(conn)))
    }

    private func resultName(_ result: MDRResult) -> String {
        String(cString: mdrResultString(result))
    }

    private func nonEmpty(_ string: String) -> String? {
        string.isEmpty ? nil : string
    }
}

private let mdrOK = MDRResult(MDR_RESULT_OK)
private let mdrInProgress = MDRResult(MDR_RESULT_INPROGRESS)
private let mdrTimeout = MDRResult(MDR_RESULT_ERROR_TIMEOUT)
