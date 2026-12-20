// Conversions between libmdr's C values and the HeadphoneKit model.
// Pure functions: nothing here talks to the headset.

import CMDR
import HeadphoneKit

extension NoiseMode {
    /// nil for modes this app does not expose (wind noise reduction) or does not know.
    init?(mdr: MDRNoiseMode) {
        switch mdr {
        case MDR_NOISE_MODE_OFF: self = .off
        case MDR_NOISE_MODE_CANCELLING: self = .cancelling
        case MDR_NOISE_MODE_AMBIENT: self = .ambient
        default: return nil
        }
    }

    var mdr: MDRNoiseMode {
        switch self {
        case .off: return MDR_NOISE_MODE_OFF
        case .cancelling: return MDR_NOISE_MODE_CANCELLING
        case .ambient: return MDR_NOISE_MODE_AMBIENT
        }
    }
}

extension ListeningMode {
    init?(mdr: MDRListeningMode) {
        switch mdr {
        case MDR_LISTENING_STANDARD: self = .standard
        case MDR_LISTENING_BACKGROUND_MUSIC: self = .backgroundMusic
        case MDR_LISTENING_CINEMA: self = .cinema
        case MDR_LISTENING_VOICE_BOOST: self = .voiceBoost
        case MDR_LISTENING_SOUND_LEAKAGE_REDUCTION: self = .soundLeakageReduction
        default: return nil
        }
    }

    var mdr: MDRListeningMode {
        switch self {
        case .standard: return MDR_LISTENING_STANDARD
        case .backgroundMusic: return MDR_LISTENING_BACKGROUND_MUSIC
        case .cinema: return MDR_LISTENING_CINEMA
        case .voiceBoost: return MDR_LISTENING_VOICE_BOOST
        case .soundLeakageReduction: return MDR_LISTENING_SOUND_LEAKAGE_REDUCTION
        }
    }
}

extension ConnectionPriority {
    init?(mdr: MDRAudioPriority) {
        switch mdr {
        case MDR_AUDIO_PRIORITY_QUALITY: self = .soundQuality
        case MDR_AUDIO_PRIORITY_STABILITY: self = .stableConnection
        default: return nil
        }
    }

    var mdr: MDRAudioPriority {
        switch self {
        case .soundQuality: return MDR_AUDIO_PRIORITY_QUALITY
        case .stableConnection: return MDR_AUDIO_PRIORITY_STABILITY
        }
    }
}

/// Reads a fixed-size C `char[N]` field (imported by Swift as a tuple) up to its first NUL.
func fixedCString<T>(_ tuple: T) -> String {
    withUnsafeBytes(of: tuple) { raw in
        String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    }
}

/// Bluetooth addresses come as "aa-bb-.." from macOS and "AA:BB:.." from the headset.
func normalizedAddress(_ address: String) -> String {
    String(address.uppercased().map { $0 == "-" ? ":" : $0 })
}

/// The device id is the address exactly as the headset spells it, because it
/// is sent back verbatim in device commands. Only the comparison with this
/// Mac's address is normalized.
func pairedDevice(from c: MDRPairedDevice, thisMacAddress: String?) -> PairedDevice {
    let address = fixedCString(c.macAddress)
    return PairedDevice(
        id: address,
        name: fixedCString(c.name),
        isConnected: c.connected == MDR_TRUE,
        isPlaybackDevice: c.playback_device == MDR_TRUE,
        isThisMac: thisMacAddress.map { normalizedAddress($0) == normalizedAddress(address) } ?? false
    )
}

/// The level to send when switching to ambient sound. Outside ambient mode
/// the headset can report a level that it would refuse; like the reference
/// client, fall back to the maximum.
func ambientLevelForAmbientMode(current: UInt32, range: ClosedRange<Int>) -> UInt32 {
    range.contains(Int(current)) ? current : UInt32(max(range.upperBound, 0))
}

/// Only these settings tell us to expect a disconnect if accepted.
private func alertRequiresDisconnect(_ identifier: String) -> Bool {
    switch identifier {
    case "DISCONNECT_CAUSED_BY_CONNECTION_MODE_CHANGE",
        "DISCONNECT_CAUSED_BY_CHANGING_MULTIPOINT",
        "DISCONNECT_CAUSED_BY_CHANGING_MULTIPOINT_LDAC_DISABLE",
        "DISCONNECT_CAUSED_BY_CHANGING_KEY_ASSIGN":
        return true
    default:
        return false
    }
}

func expectsDisconnect(after intent: HeadphoneIntent, alert: String?) -> Bool {
    switch intent {
    case .powerOff: return true
    case .answerAlert(accept: true): return alert.map(alertRequiresDisconnect) == true
    default: return false
    }
}

func alertMessage(forIdentifier identifier: String) -> String {
    if alertRequiresDisconnect(identifier) {
        return "The headphones will disconnect briefly to apply this change. Continue?"
    }
    switch identifier {
    case "BATTERY_CONSUMPTION_INCREASE_DUE_TO_EQ_AND_UPSCALING":
        return "This setting makes the battery drain faster. Continue?"
    case "":
        return "The headphones ask you to confirm this change. Continue?"
    default:
        let readable = String(identifier.lowercased().map { $0 == "_" ? " " : $0 })
        return "The headphones ask you to confirm this change (\(readable)). Continue?"
    }
}

/// The WH-1000XM6 has a single battery; earbuds would report several.
func batterySummary(_ batteries: [MDRBattery]) -> (percent: Int?, isCharging: Bool) {
    guard let first = batteries.first else { return (nil, false) }
    return (Int(first.level_percent), first.charging == MDR_CHARGING_YES)
}

/// The headset does not send names for its equalizer presets, so the app
/// carries its own, in the wording of the Sony app.
func presetName(_ id: MDREqualizerPreset) -> String {
    switch id {
    case MDR_EQ_OFF: return "Off"
    case MDR_EQ_ROCK: return "Rock"
    case MDR_EQ_POP: return "Pop"
    case MDR_EQ_JAZZ: return "Jazz"
    case MDR_EQ_DANCE: return "Dance"
    case MDR_EQ_EDM: return "EDM"
    case MDR_EQ_R_AND_B_HIP_HOP: return "R&B / Hip-Hop"
    case MDR_EQ_ACOUSTIC: return "Acoustic"
    case MDR_EQ_BRIGHT: return "Bright"
    case MDR_EQ_EXCITED: return "Excited"
    case MDR_EQ_MELLOW: return "Mellow"
    case MDR_EQ_RELAXED: return "Relaxed"
    case MDR_EQ_VOCAL: return "Vocal"
    case MDR_EQ_TREBLE: return "Treble Boost"
    case MDR_EQ_BASS: return "Bass Boost"
    case MDR_EQ_SPEECH: return "Speech"
    case MDR_EQ_HEAVY: return "Heavy"
    case MDR_EQ_CLEAR: return "Clear"
    case MDR_EQ_HARD: return "Hard"
    case MDR_EQ_SOFT: return "Soft"
    case MDR_EQ_GAMING: return "Gaming"
    case MDR_EQ_FPS_1: return "FPS 1"
    case MDR_EQ_FPS_2: return "FPS 2"
    case MDR_EQ_FPS_3: return "FPS 3"
    case MDR_EQ_CUSTOM: return "Custom"
    case MDR_EQ_USER_1...MDR_EQ_USER_5: return "User \(id - MDR_EQ_USER_1 + 1)"
    default: return "Preset \(id)"
    }
}

/// Only the custom and user presets let the bands be moved.
func isAdjustablePreset(_ id: MDREqualizerPreset) -> Bool {
    id == MDR_EQ_CUSTOM || (MDR_EQ_USER_1...MDR_EQ_USER_5).contains(id)
}
