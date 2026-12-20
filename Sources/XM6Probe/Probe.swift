// XM6Probe: diagnostic tool for the link with a Sony WH-1000XM6.
//
// It connects to the headset the same way XM6Menu does and writes a plain
// text report. It never opens the Bluetooth link by itself: if macOS is not
// already connected to the headset, it says so and stops.
//
// Usage (as an app bundle, so that macOS grants it its own Bluetooth access):
//   open -W build/XM6Probe.app --args --out /abs/path/report.txt
//
// Options:
//   --toggle-noise   also switch the noise control mode once, check that the
//                    headset reports the change, then restore the original mode.
//   --hold <seconds> keep the control channel open for that long, log every
//                    event the headset sends, and reopen the session when it
//                    drops (used to check that the Sony phone app keeps working
//                    while the Mac is connected).
//   --packets        log every protocol frame sent and received.
//   --watch <seconds> run the same controller as XM6Menu for that long and log
//                    every change it reports (link state and headset state).
//   --do <action>    with --watch, repeatable: once connected, perform the
//                    actions in order, 3 s apart. Actions: noise:off|cancelling|
//                    ambient, ambient:<level>, auto-ambient:on|off,
//                    listening:standard|bgm|cinema, preset:<id>, bands:<a,b,..>,
//                    priority:quality|stable, playback:<address>,
//                    connect:<address>, disconnect:<address>, power-off, panel
//                    (as if the menu bar panel had been opened), wait.
//
// Exit codes: 0 ok, 1 timeout or protocol error, 2 not connected to this Mac,
//             3 Bluetooth access denied, 4 headset not paired, 64 bad usage.

import CMDR
import CoreBluetooth
import Foundation
import HeadphoneKit
import IOBluetooth
import MDRBridge

let deviceName = "WH-1000XM6"
let pollInterval: TimeInterval = 0.03

// MARK: - Report

final class Report {
    private let handle: FileHandle
    private let started = Date()

    init?(path: String) {
        FileManager.default.createFile(atPath: path, contents: nil)
        guard let handle = FileHandle(forWritingAtPath: path) else { return nil }
        self.handle = handle
    }

    func line(_ text: String) {
        let elapsed = String(format: "%6.2f", Date().timeIntervalSince(started))
        handle.write(Data("[\(elapsed)s] \(text)\n".utf8))
    }
}

// MARK: - Arguments

func argumentValue(_ name: String) -> String? {
    let args = CommandLine.arguments
    guard let index = args.firstIndex(of: name), index + 1 < args.count else { return nil }
    return args[index + 1]
}

/// Set once in `main` before the probe thread starts.
var report: Report!

// MARK: - Small helpers over the C API

let ok = MDRResult(MDR_RESULT_OK)
let inProgress = MDRResult(MDR_RESULT_INPROGRESS)

func name(of result: MDRResult) -> String {
    String(cString: mdrResultString(result))
}

func finish(_ code: Int32) -> Never {
    report.line("EXIT \(code)")
    exit(code)
}

func text(_ headphones: OpaquePointer, _ key: MDRText, index: UInt32 = 0) -> String {
    var buffer = [CChar](repeating: 0, count: 512)
    var size = UInt32(buffer.count)
    let result = mdrHeadphonesGetText(headphones, key, index, &buffer, &size)
    guard result == ok else { return "<\(name(of: result))>" }
    buffer[buffer.count - 1] = 0
    return String(cString: buffer)
}

func value(_ headphones: OpaquePointer, _ key: MDRValue, index: UInt32 = 0) -> String {
    var out: Int32 = 0
    let result = mdrHeadphonesGetValue(headphones, key, index, &out)
    return result == ok ? String(out) : "<\(name(of: result))>"
}

func availability(_ headphones: OpaquePointer, _ feature: MDRFeature) -> String {
    var out = MDRFeatureAvailability(0)
    let result = mdrHeadphonesGetFeature(headphones, feature, &out)
    guard result == ok else { return "<\(name(of: result))>" }
    switch out {
    case MDR_AVAILABILITY_AVAILABLE: return "available"
    case MDR_AVAILABILITY_UNAVAILABLE: return "unavailable"
    default: return "unknown"
    }
}

func fixedString<T>(_ tuple: T) -> String {
    withUnsafeBytes(of: tuple) { raw in
        let bytes = raw.prefix { $0 != 0 }
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// Runs `body` every poll interval until it returns a value or the deadline passes.
func waitUntil<T>(seconds: TimeInterval, _ body: () -> T?) -> T? {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if let value = body() { return value }
        Thread.sleep(forTimeInterval: pollInterval)
    }
    return nil
}

// MARK: - Bluetooth authorization

final class AuthorizationPrompt: NSObject, CBCentralManagerDelegate {
    private var manager: CBCentralManager?
    func trigger() { manager = CBCentralManager(delegate: self, queue: .main) }
    func centralManagerDidUpdateState(_ central: CBCentralManager) {}
}

func authorizationName(_ value: CBManagerAuthorization) -> String {
    switch value {
    case .allowedAlways: return "allowedAlways"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notDetermined"
    @unknown default: return "unknown"
    }
}

// MARK: - Dump of the headset state

func dumpState(_ h: OpaquePointer) {
    report.line("model: \(text(h, MDR_TEXT_MODEL_NAME))")
    report.line("firmware: \(text(h, MDR_TEXT_FIRMWARE_VERSION))")

    var batteries = [MDRBattery](repeating: MDRBattery(), count: 4)
    var batteryCount = UInt32(batteries.count)
    let batteryResult = mdrHeadphonesGetBatteries(h, &batteries, &batteryCount)
    report.line("batteries: \(name(of: batteryResult)) count=\(batteryCount)")
    for battery in batteries.prefix(Int(min(batteryCount, 4))) {
        report.line("  part=\(battery.part) level=\(battery.level_percent)% charging=\(battery.charging)")
    }

    let features: [(String, MDRFeature)] = [
        ("NOISE_CANCELLING", MDR_FEATURE_NOISE_CANCELLING),
        ("AMBIENT_SOUND", MDR_FEATURE_AMBIENT_SOUND),
        ("LISTENING_MODE", MDR_FEATURE_LISTENING_MODE),
        ("EQUALIZER", MDR_FEATURE_EQUALIZER),
        ("PAIRED_DEVICE_MANAGEMENT", MDR_FEATURE_PAIRED_DEVICE_MANAGEMENT),
        ("CONNECTION_MODE", MDR_FEATURE_CONNECTION_MODE),
        ("SHUTDOWN", MDR_FEATURE_SHUTDOWN),
    ]
    for (label, feature) in features {
        report.line("feature \(label): \(availability(h, feature))")
    }

    var noise = MDRNoiseControl()
    let noiseResult = mdrHeadphonesGetNoiseControl(h, MDR_PROPERTY_CURRENT, &noise)
    report.line("noise: \(name(of: noiseResult)) mode=\(noise.mode) ambient_level=\(noise.ambient_level) "
        + "focus_on_voice=\(noise.focus_on_voice) adaptive=\(noise.adaptive_ambient) "
        + "level_range=\(value(h, MDR_VALUE_AMBIENT_LEVEL_MIN))...\(value(h, MDR_VALUE_AMBIENT_LEVEL_MAX))")

    var listening = MDRListening()
    let listeningResult = mdrHeadphonesGetListening(h, MDR_PROPERTY_CURRENT, &listening)
    report.line("listening: \(name(of: listeningResult)) mode=\(listening.mode)")
    for mode in 0..<5 as Range<UInt32> {
        var status = MDRListeningStatus()
        let statusResult = mdrHeadphonesGetListeningStatus(h, MDRListeningMode(mode), &status)
        report.line("  listening mode \(mode): \(name(of: statusResult)) available=\(status.available) blockers=\(status.blockers)")
    }
    let listeningFeatures: [(String, MDRFeature)] = [
        ("BACKGROUND_MUSIC", MDR_FEATURE_LISTENING_BACKGROUND_MUSIC),
        ("CINEMA", MDR_FEATURE_LISTENING_CINEMA),
        ("VOICE_BOOST", MDR_FEATURE_LISTENING_VOICE_BOOST),
        ("SOUND_LEAKAGE_REDUCTION", MDR_FEATURE_LISTENING_SOUND_LEAKAGE_REDUCTION),
    ]
    for (label, feature) in listeningFeatures {
        report.line("  feature LISTENING_\(label): \(availability(h, feature))")
    }

    var equalizer = MDREqualizer()
    let equalizerResult = mdrHeadphonesGetEqualizer(h, MDR_PROPERTY_CURRENT, &equalizer)
    report.line("equalizer: \(name(of: equalizerResult)) preset=\(equalizer.preset) band_count=\(equalizer.band_count) "
        + "available=\(equalizer.available) clear_bass=\(equalizer.clear_bass)")
    var presets = [MDREqualizerPreset](repeating: 0, count: 64)
    var presetCount = UInt32(presets.count)
    let presetsResult = mdrHeadphonesGetEqualizerPresets(h, &presets, &presetCount)
    report.line("  presets: \(name(of: presetsResult)) count=\(presetCount)")
    for index in 0..<Int(min(presetCount, 64)) {
        report.line("    preset id=\(presets[index]) name=\(text(h, MDR_TEXT_EQUALIZER_PRESET_NAME, index: UInt32(index)))")
    }
    var bands = [Int32](repeating: 0, count: 16)
    var bandCount = UInt32(bands.count)
    let bandsResult = mdrHeadphonesGetEqualizerBands(h, MDR_PROPERTY_CURRENT, &bands, &bandCount)
    report.line("  bands: \(name(of: bandsResult)) count=\(bandCount) values=\(Array(bands.prefix(Int(min(bandCount, 16))))) "
        + "range=\(value(h, MDR_VALUE_EQUALIZER_BAND_MIN, index: equalizer.band_count))..."
        + "\(value(h, MDR_VALUE_EQUALIZER_BAND_MAX, index: equalizer.band_count)) "
        + "step=\(value(h, MDR_VALUE_EQUALIZER_BAND_STEP, index: equalizer.band_count))")
    let frequencies = (0..<min(bandCount, 16)).map { value(h, MDR_VALUE_EQUALIZER_BAND_FREQUENCY, index: $0) }
    report.line("  band frequencies (Hz): \(frequencies.joined(separator: ", "))")

    var devices = [MDRPairedDevice](repeating: MDRPairedDevice(), count: 16)
    var deviceCount = UInt32(devices.count)
    let devicesResult = mdrHeadphonesGetPairedDevices(h, &devices, &deviceCount)
    report.line("paired devices: \(name(of: devicesResult)) count=\(deviceCount)")
    for device in devices.prefix(Int(min(deviceCount, 16))) {
        report.line("  name=\(fixedString(device.name)) connected=\(device.connected) playback=\(device.playback_device)")
    }

    var connectionMode = MDRConnectionMode()
    let connectionResult = mdrHeadphonesGetConnectionMode(h, MDR_PROPERTY_CURRENT, &connectionMode)
    report.line("connection mode: \(name(of: connectionResult)) audio_priority=\(connectionMode.audio_priority) "
        + "(1 = sound quality, 2 = stable connection)")
}

// MARK: - Session

struct Session {
    let backend: OpaquePointer
    let conn: UnsafeMutablePointer<MDRConnection>
    let headphones: OpaquePointer

    func close() {
        mdrHeadphonesDestroy(headphones)
        mdrConnectionDisconnect(conn)
        mdrConnectionMacOSDestroy(backend)
    }
}

/// Opens the control channel (RFCOMM, protocol V2), creates the headphones
/// object and waits for its initialization. Logs and returns nil on failure.
func openSession(address: String) -> Session? {
    guard let backend = mdrConnectionMacOSCreate(), let conn = mdrConnectionMacOSGet(backend) else {
        report.line("could not create the macOS connection backend")
        return nil
    }
    func fail(_ message: String) -> Session? {
        report.line(message)
        mdrConnectionDisconnect(conn)
        mdrConnectionMacOSDestroy(backend)
        return nil
    }
    let connectResult = mdrConnectionConnect(conn, address, MDR_SERVICE_UUID_V2)
    report.line("mdrConnectionConnect: \(name(of: connectResult))")
    guard connectResult == ok || connectResult == inProgress else {
        return fail("connect error: \(String(cString: mdrConnectionGetLastError(conn)))")
    }
    var lastPoll = inProgress
    let channelOpen: Bool? = waitUntil(seconds: 15) {
        lastPoll = mdrConnectionPoll(conn, 0)
        if lastPoll == ok { return true }
        if lastPoll != inProgress && lastPoll != MDRResult(MDR_RESULT_ERROR_TIMEOUT) { return false }
        return nil
    }
    guard channelOpen == true else {
        return fail("TIMEOUT connect: last poll \(name(of: lastPoll)), "
            + "error: \(String(cString: mdrConnectionGetLastError(conn)))")
    }
    report.line("control channel open")

    var created: OpaquePointer?
    let createResult = mdrHeadphonesCreate(MDR_ABI_VERSION, conn, MDR_PROTOCOL_V2, &created)
    guard createResult == ok, let h = created else {
        return fail("mdrHeadphonesCreate: \(name(of: createResult))")
    }
    if CommandLine.arguments.contains("--packets") {
        mdrDebugSetPacketCallback(h, { _, direction, packetID, frame, size in
            let bytes = UnsafeBufferPointer(start: frame, count: Int(max(size, 0)))
            let hex = bytes.prefix(40).map { String(format: "%02x", $0) }.joined()
            report.line("    \(direction == MDR_PACKET_DIRECTION_TX ? "TX" : "RX") #\(packetID) len=\(size) \(hex)")
        }, nil)
    }
    let initResult = mdrHeadphonesRequestInit(h, MDR_HEADPHONES_INIT_DEFAULT)
    report.line("mdrHeadphonesRequestInit: \(name(of: initResult))")
    var pollError: MDRResult?
    let initialized: Bool? = waitUntil(seconds: 20) {
        var event = MDR_EVENT_NONE
        let result = mdrHeadphonesPoll(h, &event)
        if result != ok { pollError = result; return false }
        return event == MDR_EVENT_INITIALIZE_COMPLETE ? true : nil
    }
    guard initialized == true else {
        report.line("TIMEOUT init: poll \(pollError.map(name(of:)) ?? "no error"), "
            + "last error: \(text(h, MDR_TEXT_LAST_ERROR)), "
            + "backend: \(String(cString: mdrConnectionGetLastError(conn)))")
        mdrHeadphonesDestroy(h)
        mdrConnectionDisconnect(conn)
        mdrConnectionMacOSDestroy(backend)
        return nil
    }
    report.line("INIT OK")
    return Session(backend: backend, conn: conn, headphones: h)
}

// MARK: - Write check

/// Stages `mode`, commits it, and waits until the headset reports it as current.
func setNoiseMode(_ h: OpaquePointer, to mode: MDRNoiseMode) -> Bool {
    var desired = MDRNoiseControl()
    guard mdrHeadphonesGetNoiseControl(h, MDR_PROPERTY_DESIRED, &desired) == ok else { return false }
    desired.mode = mode
    let setResult = mdrHeadphonesSetNoiseControl(h, &desired)
    report.line("  set noise mode \(mode): \(name(of: setResult))")
    guard setResult == ok else { return false }

    var committed = false
    let reported: Bool? = waitUntil(seconds: 10) {
        var event = MDR_EVENT_NONE
        guard mdrHeadphonesPoll(h, &event) == ok else { return false }
        if !committed, mdrHeadphonesIsReady(h) == MDR_TRUE {
            let commitResult = mdrHeadphonesRequestCommit(h)
            report.line("  commit: \(name(of: commitResult))")
            guard commitResult == ok else { return false }
            committed = true
        }
        var current = MDRNoiseControl()
        guard mdrHeadphonesGetNoiseControl(h, MDR_PROPERTY_CURRENT, &current) == ok else { return nil }
        return committed && current.mode == mode ? true : nil
    }
    return reported == true
}

func toggleNoise(_ h: OpaquePointer) -> Bool {
    var current = MDRNoiseControl()
    guard mdrHeadphonesGetNoiseControl(h, MDR_PROPERTY_CURRENT, &current) == ok else {
        report.line("TOGGLE FAILED: cannot read the noise control state")
        return false
    }
    let original = current.mode
    let other = original == MDR_NOISE_MODE_CANCELLING ? MDR_NOISE_MODE_AMBIENT : MDR_NOISE_MODE_CANCELLING
    report.line("toggle noise mode: \(original) -> \(other)")
    guard setNoiseMode(h, to: other) else {
        report.line("TOGGLE FAILED: the headset did not report mode \(other)")
        return false
    }
    report.line("TOGGLE OK")
    Thread.sleep(forTimeInterval: 2)
    guard setNoiseMode(h, to: original) else {
        report.line("RESTORE FAILED: the headset did not report mode \(original)")
        return false
    }
    report.line("RESTORE OK")
    return true
}

// MARK: - Hold

let eventNames: [MDREvent: String] = [
    MDR_EVENT_IDENTITY_CHANGED: "IDENTITY", MDR_EVENT_BATTERY_CHANGED: "BATTERY",
    MDR_EVENT_PLAYBACK_CHANGED: "PLAYBACK", MDR_EVENT_NOISE_CONTROL_CHANGED: "NOISE_CONTROL",
    MDR_EVENT_LISTENING_MODE_CHANGED: "LISTENING_MODE", MDR_EVENT_EQUALIZER_CHANGED: "EQUALIZER",
    MDR_EVENT_PAIRED_DEVICES_CHANGED: "PAIRED_DEVICES", MDR_EVENT_CONNECTION_MODE_CHANGED: "CONNECTION_MODE",
    MDR_EVENT_SYNC_COMPLETE: "SYNC_COMPLETE", MDR_EVENT_ALERT: "ALERT", MDR_EVENT_NEED_SYNC: "NEED_SYNC",
    MDR_EVENT_UNHANDLED: "UNHANDLED", MDR_EVENT_WEARING_STATUS_CHANGED: "WEARING_STATUS",
]

func isLinkUp() -> Bool {
    DispatchQueue.main.sync {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.first(where: { $0.name == deviceName })?.isConnected() ?? false
    }
}

func describeDevices(_ h: OpaquePointer) -> String {
    var devices = [MDRPairedDevice](repeating: MDRPairedDevice(), count: 16)
    var count = UInt32(devices.count)
    guard mdrHeadphonesGetPairedDevices(h, &devices, &count) == ok else { return "?" }
    return devices.prefix(Int(min(count, 16))).map {
        "\(fixedString($0.name).prefix(8)):\($0.connected == MDR_TRUE ? "c" : "-")\($0.playback_device == MDR_TRUE ? "p" : "-")"
    }.joined(separator: " ")
}

/// Keeps a session alive until the deadline, logging headset events. When the
/// session drops, waits 2 s and opens a new one, like the app would.
/// Returns the number of drops.
func hold(_ first: Session, address: String, seconds: TimeInterval) -> (drops: Int, last: Session?) {
    report.line("HOLD for \(Int(seconds)) s")
    let deadline = Date().addingTimeInterval(seconds)
    var session: Session? = first
    var drops = 0
    while Date() < deadline {
        guard let current = session else {
            Thread.sleep(forTimeInterval: 2)
            report.line("  reopening: link to this Mac up = \(isLinkUp())")
            guard isLinkUp() else { continue }
            session = openSession(address: address)
            continue
        }
        let h = current.headphones
        var lastNoise = MDRNoiseControl()
        _ = mdrHeadphonesGetNoiseControl(h, MDR_PROPERTY_CURRENT, &lastNoise)
        var lastDevices = describeDevices(h)
        report.line("  session up: noise mode=\(lastNoise.mode) devices=[\(lastDevices)]")
        var pendingSync = MDR_HEADPHONES_SYNC_NONE
        let dropped: Bool? = waitUntil(seconds: deadline.timeIntervalSinceNow) {
            var event = MDR_EVENT_NONE
            let result = mdrHeadphonesPoll(h, &event)
            guard result == ok else {
                report.line("  DROP: poll \(name(of: result)); libmdr: \(text(h, MDR_TEXT_LAST_ERROR)); "
                    + "backend: \(String(cString: mdrConnectionGetLastError(current.conn))); "
                    + "link to this Mac up = \(isLinkUp())")
                return true
            }
            if event != MDR_EVENT_NONE { report.line("  event \(eventNames[event] ?? String(event))") }
            if event == MDR_EVENT_NEED_SYNC {
                var flags = MDR_HEADPHONES_SYNC_NONE
                if mdrHeadphonesGetSync(h, &flags) == ok { pendingSync |= flags }
            }
            if pendingSync != MDR_HEADPHONES_SYNC_NONE, mdrHeadphonesIsReady(h) == MDR_TRUE {
                _ = mdrHeadphonesRequestSync(h, pendingSync)
                pendingSync = MDR_HEADPHONES_SYNC_NONE
            }
            var noise = MDRNoiseControl()
            if mdrHeadphonesGetNoiseControl(h, MDR_PROPERTY_CURRENT, &noise) == ok,
               noise.mode != lastNoise.mode || noise.ambient_level != lastNoise.ambient_level {
                report.line("  noise changed: mode=\(noise.mode) ambient_level=\(noise.ambient_level)")
                lastNoise = noise
            }
            if event == MDR_EVENT_PAIRED_DEVICES_CHANGED {
                let devices = describeDevices(h)
                if devices != lastDevices { report.line("  devices: [\(devices)]"); lastDevices = devices }
            }
            return nil
        }
        if dropped == true {
            drops += 1
            current.close()
            session = nil
        }
    }
    report.line("HOLD END: \(drops) drop(s), session up at the end = \(session != nil)")
    return (drops, session)
}

// MARK: - Probe sequence (runs off the main thread)

func runProbe() -> Never {
    report.line("XM6Probe started, looking for \(deviceName)")

    // 1. Bluetooth authorization.
    report.line("bluetooth authorization: \(authorizationName(CBManager.authorization))")
    if CBManager.authorization == .notDetermined {
        let prompt = AuthorizationPrompt()
        DispatchQueue.main.sync { prompt.trigger() }
        report.line("waiting for the Bluetooth permission prompt to be answered (up to 90 s)")
        _ = waitUntil(seconds: 90) { CBManager.authorization == .notDetermined ? nil : true }
        report.line("bluetooth authorization: \(authorizationName(CBManager.authorization))")
    }
    guard CBManager.authorization == .allowedAlways else {
        report.line("BLUETOOTH DENIED")
        finish(3)
    }

    // 2. Find the paired headset. IOBluetooth is used from the main thread.
    let found: (address: String, connected: Bool)? = DispatchQueue.main.sync {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let device = paired.first(where: { $0.name == deviceName }) else { return nil }
        return (device.addressString ?? "", device.isConnected())
    }
    guard let found else {
        report.line("NOT PAIRED: no device named \(deviceName) is paired with this Mac")
        finish(4)
    }
    let address = found.address.uppercased().replacingOccurrences(of: "-", with: ":")
    report.line("paired device found, connected to this Mac: \(found.connected)")
    guard found.connected else {
        report.line("NOT CONNECTED TO THIS MAC")
        finish(2)
    }

    // 3 and 4. Open the control channel and initialize.
    guard let session = openSession(address: address) else { finish(1) }
    let h = session.headphones

    // 5. Pull the values the headset does not push by itself (battery), then
    //    read everything the app will show.
    let syncResult = mdrHeadphonesRequestSync(h, MDR_HEADPHONES_SYNC_DEFAULT)
    report.line("mdrHeadphonesRequestSync: \(name(of: syncResult))")
    let synced: Bool? = waitUntil(seconds: 10) {
        var event = MDR_EVENT_NONE
        guard mdrHeadphonesPoll(h, &event) == ok else { return false }
        return event == MDR_EVENT_SYNC_COMPLETE ? true : nil
    }
    report.line(synced == true ? "SYNC OK" : "TIMEOUT sync (continuing)")
    dumpState(h)

    if CommandLine.arguments.contains("--toggle-noise") {
        guard toggleNoise(h) else {
            session.close()
            finish(1)
        }
    }

    if let holdSeconds = argumentValue("--hold").flatMap(TimeInterval.init) {
        let outcome = hold(session, address: address, seconds: holdSeconds)
        outcome.last?.close()
        report.line("DONE")
        finish(outcome.drops == 0 ? 0 : 1)
    }

    // 6. Close cleanly.
    session.close()
    report.line("DONE")
    finish(0)
}

// MARK: - Watch mode (runs on the main thread, through the app's own controller)

enum WatchAction {
    case intent(HeadphoneIntent)
    case panelOpened
    case wait

    init?(_ text: String) {
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        let value = parts.count > 1 ? parts[1] : ""
        switch (parts[0], value) {
        case ("noise", "off"): self = .intent(.setNoiseMode(.off))
        case ("noise", "cancelling"): self = .intent(.setNoiseMode(.cancelling))
        case ("noise", "ambient"): self = .intent(.setNoiseMode(.ambient))
        case ("auto-ambient", "on"): self = .intent(.setAutoAmbient(true))
        case ("auto-ambient", "off"): self = .intent(.setAutoAmbient(false))
        case ("listening", "standard"): self = .intent(.setListeningMode(.standard))
        case ("listening", "bgm"): self = .intent(.setListeningMode(.backgroundMusic))
        case ("listening", "cinema"): self = .intent(.setListeningMode(.cinema))
        case ("priority", "quality"): self = .intent(.setConnectionPriority(.soundQuality))
        case ("priority", "stable"): self = .intent(.setConnectionPriority(.stableConnection))
        case ("power-off", _): self = .intent(.powerOff)
        case ("panel", _): self = .panelOpened
        case ("wait", _): self = .wait
        case ("ambient", _):
            guard let level = Int(value) else { return nil }
            self = .intent(.setAmbientLevel(level))
        case ("preset", _):
            guard let id = UInt32(value) else { return nil }
            self = .intent(.setEqualizerPreset(id))
        case ("bands", _):
            let bands = value.split(separator: ",").compactMap { Int($0) }
            guard !bands.isEmpty else { return nil }
            self = .intent(.setEqualizerBands(bands))
        case ("playback", _) where !value.isEmpty: self = .intent(.switchPlayback(to: value))
        case ("connect", _) where !value.isEmpty: self = .intent(.connectDevice(value))
        case ("disconnect", _) where !value.isEmpty: self = .intent(.disconnectDevice(value))
        default: return nil
        }
    }
}

func describe(_ link: LinkState, _ state: HeadphoneState?) -> String {
    guard let state else { return "link=\(link)" }
    let battery = state.batteryPercent.map { "\($0)%" } ?? "?"
    let noise = state.noise.map {
        "\($0.mode.map { "\($0)" } ?? "unknown") level=\($0.ambientLevel) auto=\($0.autoAmbient.map { "\($0)" } ?? "n/a")"
    } ?? "n/a"
    let listening = state.listening.map {
        "\($0.mode.map { "\($0)" } ?? "unknown") options=\($0.options.map { "\($0.mode)\($0.isAvailable ? "" : "(unavailable)")" })"
    } ?? "n/a"
    let equalizer = state.equalizer.map {
        "\(presetLabel($0)) bands=\($0.bands) adjustable=\($0.isAdjustable)"
    } ?? "n/a"
    let devices = state.devices.map { list in
        list.map { "\($0.name)\($0.isThisMac ? "(this Mac)" : "")\($0.isConnected ? "+" : "-")\($0.isPlaybackDevice ? "*" : "")" }
            .joined(separator: ", ")
    } ?? "n/a"
    let priority = state.connection.map { $0.priority.map { "\($0)" } ?? "unknown" } ?? "n/a"
    return "link=\(link) battery=\(battery)\(state.isCharging ? " charging" : "") noise=[\(noise)] "
        + "listening=[\(listening)] eq=[\(equalizer)] devices=[\(devices)] priority=\(priority) "
        + "alert=\(state.pendingAlert ?? "none")"
}

func presetLabel(_ equalizer: Equalizer) -> String {
    let name = equalizer.presets.first { $0.id == equalizer.presetID }?.name ?? "?"
    return "\(equalizer.presetID) \(name)"
}

/// Kept alive for the whole run.
@MainActor var watchController: MDRHeadphoneController?

@MainActor
func runWatch(seconds: Double, actions: [WatchAction]) {
    report.line("XM6Probe watch started for \(Int(seconds)) s, \(actions.count) action(s)")
    let controller = MDRHeadphoneController(deviceName: deviceName)
    watchController = controller
    var pending = actions
    var lastLine = ""
    var isConnected = false
    controller.onChange = { link, state in
        isConnected = link == .connected
        let line = describe(link, state)
        if line != lastLine {
            report.line(line)
            lastLine = line
        }
    }
    controller.start()

    Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
        MainActor.assumeIsolated {
            guard !pending.isEmpty else { return }
            switch pending[0] {
            case .wait:
                pending.removeFirst()
            case .panelOpened:
                pending.removeFirst()
                report.line("DO panel opened")
                controller.panelDidOpen()
            case .intent(let intent):
                guard isConnected else { return }
                pending.removeFirst()
                report.line("DO \(intent)")
                controller.send(intent)
            }
        }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
        report.line("WATCH END, actions left: \(pending.count)")
        exit(pending.isEmpty ? 0 : 1)
    }
}

func argumentValues(_ name: String) -> [String] {
    let args = CommandLine.arguments
    return args.indices.filter { args[$0] == name && $0 + 1 < args.count }.map { args[$0 + 1] }
}

// MARK: - Entry point

@main
enum XM6ProbeMain {
    static func main() {
        guard let outPath = argumentValue("--out"), let created = Report(path: outPath) else {
            FileHandle.standardError.write(Data("usage: XM6Probe --out <file> [--toggle-noise] [--hold <seconds>]\n".utf8))
            exit(64)
        }
        report = created
        if let seconds = argumentValue("--watch").flatMap(Double.init) {
            let texts = argumentValues("--do")
            let actions = texts.compactMap { WatchAction($0) }
            guard actions.count == texts.count else {
                FileHandle.standardError.write(Data("XM6Probe: unknown --do action\n".utf8))
                exit(64)
            }
            MainActor.assumeIsolated { runWatch(seconds: seconds, actions: actions) }
            RunLoop.main.run()
        }
        Thread.detachNewThread { runProbe() }
        RunLoop.main.run()
    }
}
