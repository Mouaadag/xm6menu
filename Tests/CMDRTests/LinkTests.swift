import Testing
import CMDR

@Test func abiVersionMatchesPinnedLibrary() {
    #expect(MDR_ABI_VERSION == 11)
}

@Test func resultStringComesFromLinkedLibrary() {
    #expect(String(cString: mdrResultString(MDRResult(MDR_RESULT_OK))).isEmpty == false)
}

@Test func castAndShiftMacrosAreVisibleFromSwift() {
    #expect(MDR_NOISE_MODE_AMBIENT == 2)
    #expect(MDR_AUDIO_PRIORITY_STABILITY == 2)
    #expect(MDR_EVENT_ALERT == 19)
    #expect(MDR_HEADPHONES_INIT_DEFAULT == 0xFFFFF)
    #expect(MDR_HEADPHONES_SYNC_DEFAULT == 0xF)
    #expect(MDR_EQ_CUSTOM == 24)
}

@Test func macOSConnectionCanBeCreatedAndDestroyed() {
    let conn = mdrConnectionMacOSCreate()
    #expect(conn != nil)
    #expect(mdrConnectionMacOSGet(conn) != nil)
    mdrConnectionMacOSDestroy(conn)
}
