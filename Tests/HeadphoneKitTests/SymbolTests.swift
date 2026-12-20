import Testing
import HeadphoneKit

@Test func batterySymbolFollowsTheLevelByQuarters() {
    let levels = [0, 12, 13, 37, 38, 62, 63, 87, 88, 100]
    #expect(levels.map { batterySymbolName(percent: $0, isCharging: false) } == [
        "battery.0percent", "battery.0percent", "battery.25percent", "battery.25percent",
        "battery.50percent", "battery.50percent", "battery.75percent", "battery.75percent",
        "battery.100percent", "battery.100percent",
    ])
}

@Test func aChargingBatteryShowsTheBolt() {
    #expect(batterySymbolName(percent: 40, isCharging: true) == "battery.100percent.bolt")
}

@Test func deviceSymbolIsGuessedFromItsName() {
    func symbol(_ name: String, thisMac: Bool = false) -> String {
        PairedDevice(id: "x", name: name, isConnected: true, isPlaybackDevice: false, isThisMac: thisMac).symbolName
    }
    #expect(symbol("Someone's MacBook Pro") == "laptopcomputer")
    #expect(symbol("Work machine", thisMac: true) == "laptopcomputer")
    #expect(symbol("iPhone 15") == "iphone")
    #expect(symbol("iPad Air") == "ipad")
    #expect(symbol("Media Player Box") == "tv")
    #expect(symbol("Living room TV") == "tv")
    #expect(symbol("Apple Watch") == "applewatch")
    #expect(symbol("Pixel 9") == "dot.radiowaves.left.and.right")
}
