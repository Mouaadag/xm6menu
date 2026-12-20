import Testing
import HeadphoneKit

@Test func listeningLabelsMatchTheSonyApp() {
    #expect(ListeningMode.allCases.map(\.label) ==
        ["Standard", "Background Music", "Cinema", "Voice Boost", "Sound Leakage Reduction"])
}

@Test func frequenciesAreShortened() {
    #expect([31, 400, 1000, 2500, 16000].map(formatFrequency) == ["31", "400", "1k", "2.5k", "16k"])
}
