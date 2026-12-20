import Testing
import HeadphoneKit

private func device(connected: Bool, playing: Bool, thisMac: Bool = false) -> PairedDevice {
    PairedDevice(id: "x", name: "n", isConnected: connected, isPlaybackDevice: playing, isThisMac: thisMac)
}

@Test func deviceRowsOfferTheRightAction() {
    #expect(device(connected: true, playing: true).statusLabel == "connected, playing")
    #expect(device(connected: true, playing: true).action == .none)
    #expect(device(connected: true, playing: false).statusLabel == "connected")
    #expect(device(connected: true, playing: false).action == .switchPlayback)
    #expect(device(connected: false, playing: false).statusLabel == "not connected")
    #expect(device(connected: false, playing: false).action == .connect)
}

@Test func thisMacIsMarkedInTheDeviceName() {
    #expect(device(connected: true, playing: false, thisMac: true).displayName == "n (this Mac)")
    #expect(device(connected: true, playing: false).displayName == "n")
}
