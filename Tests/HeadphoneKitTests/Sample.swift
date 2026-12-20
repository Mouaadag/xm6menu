import HeadphoneKit

extension HeadphoneState {
    /// A connected WH-1000XM6 in a typical state, shared by the tests.
    static var sample: HeadphoneState {
        HeadphoneState(
            modelName: "WH-1000XM6",
            batteryPercent: 44,
            isCharging: false,
            noise: NoiseControl(mode: .cancelling, ambientLevel: 10, ambientRange: 1...20, autoAmbient: false),
            listening: Listening(
                mode: .standard,
                options: [
                    ListeningOption(mode: .standard, isAvailable: true),
                    ListeningOption(mode: .backgroundMusic, isAvailable: true),
                    ListeningOption(mode: .cinema, isAvailable: true),
                ]
            ),
            equalizer: Equalizer(
                presetID: 24,
                presets: [EQPreset(id: 0, name: "Off"), EQPreset(id: 17, name: "Clear"), EQPreset(id: 24, name: "Custom")],
                bands: Array(repeating: 0, count: 10),
                bandFrequenciesHz: [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000],
                bandRange: -10...10,
                isAdjustable: true
            ),
            devices: [
                PairedDevice(id: "AA:AA:AA:AA:AA:01", name: "MacBook", isConnected: true, isPlaybackDevice: true, isThisMac: true),
                PairedDevice(id: "AA:AA:AA:AA:AA:02", name: "iPhone", isConnected: true, isPlaybackDevice: false, isThisMac: false),
                PairedDevice(id: "AA:AA:AA:AA:AA:03", name: "iPad", isConnected: false, isPlaybackDevice: false, isThisMac: false),
            ],
            connection: ConnectionSetting(priority: .stableConnection),
            canPowerOff: true,
            pendingAlert: nil
        )
    }
}
