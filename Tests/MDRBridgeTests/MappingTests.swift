import Testing
import CMDR
import HeadphoneKit
@testable import MDRBridge

@Test func knownNoiseModesRoundTrip() {
    for mode in [NoiseMode.off, .cancelling, .ambient] {
        #expect(NoiseMode(mdr: mode.mdr) == mode)
    }
}

@Test func unknownRawValuesMapToNil() {
    #expect(NoiseMode(mdr: 3) == nil)
    #expect(NoiseMode(mdr: 250) == nil)
    #expect(ListeningMode(mdr: 250) == nil)
    #expect(ConnectionPriority(mdr: 0) == nil)
    #expect(ConnectionPriority(mdr: 250) == nil)
}

@Test func everyListeningModeRoundTrips() {
    for mode in ListeningMode.allCases {
        #expect(ListeningMode(mdr: mode.mdr) == mode)
    }
}

@Test func connectionPriorityMatchesLibraryConstants() {
    #expect(ConnectionPriority.soundQuality.mdr == 1)
    #expect(ConnectionPriority.stableConnection.mdr == 2)
}

@Test func pairedDeviceIsReadFromTheCStruct() {
    var c = MDRPairedDevice()
    c.connected = 1
    c.playback_device = 1
    withUnsafeMutableBytes(of: &c.macAddress) { $0.copyBytes(from: Array("AA:BB:CC:DD:EE:FF".utf8)) }
    withUnsafeMutableBytes(of: &c.name) { $0.copyBytes(from: Array("MacBook".utf8)) }
    let device = pairedDevice(from: c, thisMacAddress: "aa-bb-cc-dd-ee-ff")
    #expect(device == PairedDevice(
        id: "AA:BB:CC:DD:EE:FF", name: "MacBook",
        isConnected: true, isPlaybackDevice: true, isThisMac: true
    ))
}

@Test func anotherDeviceIsNotThisMac() {
    var c = MDRPairedDevice()
    withUnsafeMutableBytes(of: &c.macAddress) { $0.copyBytes(from: Array("11:22:33:44:55:66".utf8)) }
    #expect(pairedDevice(from: c, thisMacAddress: "aa-bb-cc-dd-ee-ff").isThisMac == false)
    #expect(pairedDevice(from: c, thisMacAddress: nil).isThisMac == false)
}

@Test func emptyBatteryListHasNoPercentage() {
    #expect(batterySummary([]).percent == nil)
    #expect(batterySummary([]).isCharging == false)
}

@Test func batterySummaryReadsTheFirstEntry() {
    var battery = MDRBattery()
    battery.level_percent = 44
    battery.charging = MDR_CHARGING_YES
    let summary = batterySummary([battery])
    #expect(summary.percent == 44)
    #expect(summary.isCharging)
    battery.charging = MDR_CHARGING_NO
    #expect(batterySummary([battery]).isCharging == false)
}

@Test func presetNamesComeFromTheBuiltInTable() {
    #expect(presetName(0) == "Off")
    #expect(presetName(16) == "Heavy")
    #expect(presetName(17) == "Clear")
    #expect(presetName(18) == "Hard")
    #expect(presetName(19) == "Soft")
    #expect(presetName(20) == "Gaming")
    #expect(presetName(24) == "Custom")
    #expect(presetName(25) == "User 1")
    #expect(presetName(26) == "User 2")
    #expect(presetName(200) == "Preset 200")
}

@Test func onlyCustomAndUserPresetsAreAdjustable() {
    #expect(isAdjustablePreset(24))
    #expect(isAdjustablePreset(25))
    #expect(isAdjustablePreset(29))
    #expect(isAdjustablePreset(17) == false)
    #expect(isAdjustablePreset(0) == false)
}

// Device commands must carry the address exactly as the headset gave it.
@Test func pairedDeviceKeepsTheHeadsetsOwnAddressSpelling() {
    var c = MDRPairedDevice()
    withUnsafeMutableBytes(of: &c.macAddress) { $0.copyBytes(from: Array("aa:bb:cc:dd:ee:ff".utf8)) }
    let device = pairedDevice(from: c, thisMacAddress: "AA-BB-CC-DD-EE-FF")
    #expect(device.id == "aa:bb:cc:dd:ee:ff")
    #expect(device.isThisMac)
}

// The library reports a headset question as a protocol identifier.
@Test func knownAlertsBecomeSentences() {
    #expect(alertMessage(forIdentifier: "DISCONNECT_CAUSED_BY_CONNECTION_MODE_CHANGE")
        == "The headphones will disconnect briefly to apply this change. Continue?")
    #expect(alertMessage(forIdentifier: "DISCONNECT_CAUSED_BY_CHANGING_MULTIPOINT")
        == "The headphones will disconnect briefly to apply this change. Continue?")
    #expect(alertMessage(forIdentifier: "BATTERY_CONSUMPTION_INCREASE_DUE_TO_EQ_AND_UPSCALING")
        == "This setting makes the battery drain faster. Continue?")
}

@Test func unknownAlertsGetAGenericSentenceWithTheirName() {
    #expect(alertMessage(forIdentifier: "CAUTION_FOR_SOMETHING_NEW")
        == "The headphones ask you to confirm this change (caution for something new). Continue?")
    #expect(alertMessage(forIdentifier: "") == "The headphones ask you to confirm this change. Continue?")
}

// Outside ambient mode the headset can report a level that is not valid for it.
@Test func switchingToAmbientRepairsAnInvalidLevel() {
    #expect(ambientLevelForAmbientMode(current: 0, range: 1...20) == 20)
    #expect(ambientLevelForAmbientMode(current: 7, range: 1...20) == 7)
    #expect(ambientLevelForAmbientMode(current: 99, range: 1...20) == 20)
}

@Test func onlyPowerOffAndAcceptedDisconnectionAlertsExpectClosure() {
    let restart = "DISCONNECT_CAUSED_BY_CONNECTION_MODE_CHANGE"
    #expect(expectsDisconnect(after: .powerOff, alert: nil))
    #expect(expectsDisconnect(after: .answerAlert(accept: true), alert: restart))
    #expect(!expectsDisconnect(after: .answerAlert(accept: false), alert: restart))
    #expect(!expectsDisconnect(after: .setNoiseMode(.off), alert: restart))
    for alert in [nil, "UNKNOWN", "BATTERY_CONSUMPTION_INCREASE_DUE_TO_EQ_AND_UPSCALING"] {
        #expect(!expectsDisconnect(after: .answerAlert(accept: true), alert: alert))
    }
}

@Test func rememberedHeadsetWinsEvenAfterItWasRenamed() {
    let renamed = HeadsetChoice(id: "AA:BB:CC:DD:EE:FF", name: "Studio")
    let other = HeadsetChoice(id: "00:11:22:33:44:55", name: "WH-1000XM6")
    #expect(HeadsetChoice.match(in: [other, renamed], model: "WH-1000XM6", rememberedID: "aa-bb-cc-dd-ee-ff") == renamed)
    #expect(HeadsetChoice.match(in: [other], model: "WH-1000XM6", rememberedID: renamed.id) == other)
    #expect(HeadsetChoice.match(in: [renamed], model: "WH-1000XM6", rememberedID: nil) == nil)
}

@Test func autoSelectionRequiresOneUnambiguousModelMatch() {
    let first = HeadsetChoice(id: "AA:BB:CC:DD:EE:FF", name: " wh-1000xm6 ")
    let second = HeadsetChoice(id: "00:11:22:33:44:55", name: "WH-1000XM6")
    let other = HeadsetChoice(id: "11:22:33:44:55:66", name: "WH-1000XM5")
    #expect(HeadsetChoice.match(in: [other, first], model: "WH-1000XM6", rememberedID: nil) == first)
    #expect(HeadsetChoice.match(in: [first, second], model: "WH-1000XM6", rememberedID: nil) == nil)
    #expect(HeadsetChoice.match(in: [other], model: "WH-1000XM6", rememberedID: nil) == nil)
}
