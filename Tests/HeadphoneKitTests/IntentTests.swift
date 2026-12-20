import Testing
import HeadphoneKit

@Test func noiseModeIsAppliedOptimistically() {
    #expect(HeadphoneState.sample.applying(.setNoiseMode(.ambient)).noise?.mode == .ambient)
}

@Test func ambientLevelIsClampedToTheDeviceRange() {
    #expect(HeadphoneState.sample.applying(.setAmbientLevel(99)).noise?.ambientLevel == 20)
}

@Test func equalizerBandsWithWrongCountAreIgnored() {
    let s = HeadphoneState.sample
    #expect(s.applying(.setEqualizerBands([1, 2])) == s)
}

@Test func equalizerBandsAreClampedToTheDeviceRange() {
    let bands = [99, -99] + Array(repeating: 3, count: 8)
    let applied = HeadphoneState.sample.applying(.setEqualizerBands(bands)).equalizer?.bands
    #expect(applied == [10, -10] + Array(repeating: 3, count: 8))
}

@Test func switchPlaybackMovesThePlaybackFlag() {
    let s = HeadphoneState.sample.applying(.switchPlayback(to: "AA:AA:AA:AA:AA:02"))
    #expect(s.devices?.filter(\.isPlaybackDevice).map(\.id) == ["AA:AA:AA:AA:AA:02"])
}

@Test func intentsWithoutLocalEffectLeaveStateUnchanged() {
    let s = HeadphoneState.sample
    let intents: [HeadphoneIntent] = [
        .powerOff, .connectToThisMac, .reconnect, .connectDevice("x"), .disconnectDevice("x"),
    ]
    for intent in intents {
        #expect(s.applying(intent) == s)
    }
}

@Test func answeringAnAlertClearsIt() {
    var s = HeadphoneState.sample
    s.pendingAlert = "Restart?"
    #expect(s.applying(.answerAlert(accept: true)).pendingAlert == nil)
}

@Test func intentOnAnAbsentFeatureIsIgnored() {
    var s = HeadphoneState.sample
    s.noise = nil
    #expect(s.applying(.setNoiseMode(.off)) == s)
}

@Test func otherSettingsAreAppliedOptimistically() {
    let s = HeadphoneState.sample
    #expect(s.applying(.setListeningMode(.cinema)).listening?.mode == .cinema)
    #expect(s.applying(.setEqualizerPreset(17)).equalizer?.presetID == 17)
    #expect(s.applying(.setConnectionPriority(.soundQuality)).connection?.priority == .soundQuality)
}

// Auto ambient sound: the headset picks the ambient level by itself.

@Test func autoAmbientIsAppliedOptimistically() {
    #expect(HeadphoneState.sample.applying(.setAutoAmbient(true)).noise?.autoAmbient == true)
}

@Test func autoAmbientIsIgnoredWhenTheHeadsetDoesNotOfferIt() {
    var s = HeadphoneState.sample
    s.noise?.autoAmbient = nil
    #expect(s.applying(.setAutoAmbient(true)) == s)
}
