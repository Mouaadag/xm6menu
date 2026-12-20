// The headset as the UI sees it. Pure values: nothing here knows about
// Bluetooth or the Sony protocol.

public enum NoiseMode: Equatable, Sendable {
    case off, cancelling, ambient
}

public struct NoiseControl: Equatable, Sendable {
    /// nil when the headset reports a mode this app does not know.
    public var mode: NoiseMode?
    public var ambientLevel: Int
    public var ambientRange: ClosedRange<Int>
    /// "Auto ambient sound": the headset picks the ambient level by itself and
    /// ignores `ambientLevel`. nil when the headset does not offer it.
    public var autoAmbient: Bool?

    public init(mode: NoiseMode?, ambientLevel: Int, ambientRange: ClosedRange<Int>, autoAmbient: Bool?) {
        self.mode = mode
        self.ambientLevel = ambientLevel
        self.ambientRange = ambientRange
        self.autoAmbient = autoAmbient
    }
}

public enum ListeningMode: Equatable, Sendable, CaseIterable {
    case standard, backgroundMusic, cinema, voiceBoost, soundLeakageReduction
}

public struct ListeningOption: Equatable, Sendable {
    public var mode: ListeningMode
    /// false when the headset currently refuses this mode (during a call, for example).
    public var isAvailable: Bool

    public init(mode: ListeningMode, isAvailable: Bool) {
        self.mode = mode
        self.isAvailable = isAvailable
    }
}

public struct Listening: Equatable, Sendable {
    /// nil when the headset reports a mode this app does not know.
    public var mode: ListeningMode?
    /// The modes this headset offers, in display order.
    public var options: [ListeningOption]

    public init(mode: ListeningMode?, options: [ListeningOption]) {
        self.mode = mode
        self.options = options
    }
}

public struct EQPreset: Hashable, Sendable {
    public var id: UInt32
    public var name: String

    public init(id: UInt32, name: String) {
        self.id = id
        self.name = name
    }
}

public struct Equalizer: Equatable, Sendable {
    public var presetID: UInt32
    public var presets: [EQPreset]
    public var bands: [Int]
    public var bandFrequenciesHz: [Int]
    public var bandRange: ClosedRange<Int>
    /// true when the current preset lets the user move the bands.
    public var isAdjustable: Bool

    public init(
        presetID: UInt32, presets: [EQPreset], bands: [Int], bandFrequenciesHz: [Int],
        bandRange: ClosedRange<Int>, isAdjustable: Bool
    ) {
        self.presetID = presetID
        self.presets = presets
        self.bands = bands
        self.bandFrequenciesHz = bandFrequenciesHz
        self.bandRange = bandRange
        self.isAdjustable = isAdjustable
    }
}

public struct PairedDevice: Equatable, Sendable, Identifiable {
    /// Bluetooth address, "AA:BB:CC:DD:EE:FF".
    public var id: String
    public var name: String
    public var isConnected: Bool
    public var isPlaybackDevice: Bool
    public var isThisMac: Bool

    public init(id: String, name: String, isConnected: Bool, isPlaybackDevice: Bool, isThisMac: Bool) {
        self.id = id
        self.name = name
        self.isConnected = isConnected
        self.isPlaybackDevice = isPlaybackDevice
        self.isThisMac = isThisMac
    }
}

public enum ConnectionPriority: Equatable, Sendable {
    case soundQuality, stableConnection
}

public struct ConnectionSetting: Equatable, Sendable {
    /// nil when the headset reports a value this app does not know.
    public var priority: ConnectionPriority?

    public init(priority: ConnectionPriority?) {
        self.priority = priority
    }
}

/// Everything the panel shows. A nil section means the headset does not offer
/// that feature, and the panel hides it.
public struct HeadphoneState: Equatable, Sendable {
    public var modelName: String
    public var batteryPercent: Int?
    public var isCharging: Bool
    public var noise: NoiseControl?
    public var listening: Listening?
    public var equalizer: Equalizer?
    public var devices: [PairedDevice]?
    public var connection: ConnectionSetting?
    public var canPowerOff: Bool
    /// A question the headset is asking before it applies a setting.
    public var pendingAlert: String?

    public init(
        modelName: String, batteryPercent: Int?, isCharging: Bool, noise: NoiseControl?,
        listening: Listening?, equalizer: Equalizer?, devices: [PairedDevice]?,
        connection: ConnectionSetting?, canPowerOff: Bool, pendingAlert: String?
    ) {
        self.modelName = modelName
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.noise = noise
        self.listening = listening
        self.equalizer = equalizer
        self.devices = devices
        self.connection = connection
        self.canPowerOff = canPowerOff
        self.pendingAlert = pendingAlert
    }
}

/// A headset paired with macOS, distinct from devices paired with the headset.
public struct HeadsetChoice: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Where the app stands with the headset.
public enum LinkState: Equatable, Sendable {
    case starting
    case bluetoothDenied
    /// No WH-1000XM6 is paired with this Mac.
    case headphonesNotFound
    case chooseHeadset([HeadsetChoice])
    /// macOS has no Bluetooth link to the headset (off, out of range, or taken
    /// by two other devices). `reason` explains a failed connection attempt.
    case notConnectedToThisMac(reason: String?)
    case connecting
    case connected
    /// The headset closed our control session because another device took
    /// control. The app does not take it back on its own.
    case yielded
    case failed(String)
}

// MARK: - Wording shown in the panel

extension ListeningMode {
    /// The name the Sony app uses for this mode.
    public var label: String {
        switch self {
        case .standard: return "Standard"
        case .backgroundMusic: return "Background Music"
        case .cinema: return "Cinema"
        case .voiceBoost: return "Voice Boost"
        case .soundLeakageReduction: return "Sound Leakage Reduction"
        }
    }
}

/// Shortens an equalizer band frequency: 400 -> "400", 2500 -> "2.5k", 16000 -> "16k".
public func formatFrequency(_ hz: Int) -> String {
    guard hz >= 1000 else { return "\(hz)" }
    let tenths = (hz + 50) / 100
    return tenths % 10 == 0 ? "\(tenths / 10)k" : "\(tenths / 10).\(tenths % 10)k"
}

/// What the button on a device row does.
public enum DeviceAction: Equatable, Sendable {
    case none, switchPlayback, connect
}

extension PairedDevice {
    public var displayName: String {
        isThisMac ? "\(name) (this Mac)" : name
    }

    public var statusLabel: String {
        if !isConnected { return "not connected" }
        return isPlaybackDevice ? "connected, playing" : "connected"
    }

    public var action: DeviceAction {
        if !isConnected { return .connect }
        return isPlaybackDevice ? .none : .switchPlayback
    }
}

// MARK: - Symbols shown in the panel (SF Symbols names)

/// The battery glyph for a charge level, by quarters.
public func batterySymbolName(percent: Int, isCharging: Bool) -> String {
    if isCharging { return "battery.100percent.bolt" }
    switch percent {
    case ..<13: return "battery.0percent"
    case ..<38: return "battery.25percent"
    case ..<63: return "battery.50percent"
    case ..<88: return "battery.75percent"
    default: return "battery.100percent"
    }
}

extension PairedDevice {
    /// A glyph for the kind of device, guessed from its name: the headset
    /// only tells us what the device is called.
    public var symbolName: String {
        let lowered = name.lowercased()
        if isThisMac || lowered.contains("macbook") { return "laptopcomputer" }
        if lowered.contains("iphone") { return "iphone" }
        if lowered.contains("ipad") { return "ipad" }
        if lowered.contains("watch") { return "applewatch" }
        if lowered.contains("imac") || lowered.contains("mac") { return "desktopcomputer" }
        if lowered.contains("tv") || lowered.contains("player") || lowered.contains("box") { return "tv" }
        return "dot.radiowaves.left.and.right"
    }
}
