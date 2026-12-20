/// Something the user asked for from the panel.
public enum HeadphoneIntent: Equatable, Sendable {
    case setNoiseMode(NoiseMode)
    case setAmbientLevel(Int)
    case setAutoAmbient(Bool)
    case setListeningMode(ListeningMode)
    case setEqualizerPreset(UInt32)
    case setEqualizerBands([Int])
    /// Device intents carry the Bluetooth address of the target device.
    case connectDevice(String)
    case disconnectDevice(String)
    case switchPlayback(to: String)
    case setConnectionPriority(ConnectionPriority)
    case answerAlert(accept: Bool)
    case powerOff
    /// Identify a renamed headset. This does not open a Bluetooth link.
    case selectHeadset(String)
    /// Ask macOS to connect the headset to this Mac.
    case connectToThisMac
    /// Take the control session back after another device took it.
    case reconnect
}

extension HeadphoneState {
    /// The state the panel should show right after the user's action, before
    /// the headset confirms it. The next report from the headset replaces it.
    public func applying(_ intent: HeadphoneIntent) -> HeadphoneState {
        var next = self
        switch intent {
        case .setNoiseMode(let mode):
            next.noise?.mode = mode
        case .setAmbientLevel(let level):
            if let range = noise?.ambientRange {
                next.noise?.ambientLevel = min(max(level, range.lowerBound), range.upperBound)
            }
        case .setAutoAmbient(let isOn):
            if noise?.autoAmbient != nil {
                next.noise?.autoAmbient = isOn
            }
        case .setListeningMode(let mode):
            next.listening?.mode = mode
        case .setEqualizerPreset(let id):
            next.equalizer?.presetID = id
        case .setEqualizerBands(let bands):
            if let equalizer, bands.count == equalizer.bands.count {
                let range = equalizer.bandRange
                next.equalizer?.bands = bands.map { min(max($0, range.lowerBound), range.upperBound) }
            }
        case .switchPlayback(let address):
            if let devices, devices.contains(where: { $0.id == address }) {
                next.devices = devices.map { device in
                    var device = device
                    device.isPlaybackDevice = device.id == address
                    return device
                }
            }
        case .setConnectionPriority(let priority):
            next.connection?.priority = priority
        case .answerAlert:
            next.pendingAlert = nil
        case .connectDevice, .disconnectDevice, .powerOff, .selectHeadset, .connectToThisMac, .reconnect:
            break
        }
        return next
    }
}
