import Testing
import HeadphoneKit

@MainActor
private func connectedStore() -> (FakeController, HeadphoneStore) {
    let fake = FakeController()
    let store = HeadphoneStore(controller: fake)
    store.start()
    fake.emit(.connected, .sample)
    return (fake, store)
}

@MainActor @Test func storeStartsTheControllerOnce() {
    let fake = FakeController()
    let store = HeadphoneStore(controller: fake)
    #expect(store.link == .starting)
    store.start()
    #expect(fake.startCount == 1)
}

@MainActor @Test func storeForwardsEveryIntentInOrder() {
    let (fake, store) = connectedStore()
    store.send(.setNoiseMode(.off))
    store.send(.setNoiseMode(.ambient))
    store.send(.setNoiseMode(.cancelling))
    #expect(fake.sent == [.setNoiseMode(.off), .setNoiseMode(.ambient), .setNoiseMode(.cancelling)])
    #expect(store.state?.noise?.mode == .cancelling)
}

@MainActor @Test func deviceReportOverridesOptimisticValue() {
    let (fake, store) = connectedStore()
    store.send(.setNoiseMode(.off))
    #expect(store.state?.noise?.mode == .off)
    fake.emit(.connected, .sample)
    #expect(store.state?.noise?.mode == .cancelling)
}

@MainActor @Test func intentsAreDroppedWhileNotConnected() {
    let fake = FakeController()
    let store = HeadphoneStore(controller: fake)
    store.start()
    fake.emit(.notConnectedToThisMac(reason: nil), nil)
    store.send(.setNoiseMode(.off))
    store.send(.reconnect)
    store.send(.connectToThisMac)
    #expect(fake.sent == [.connectToThisMac])
}

@MainActor @Test func controlsAreDisabledWhileAnAlertIsPending() {
    let fake = FakeController()
    let store = HeadphoneStore(controller: fake)
    var s = HeadphoneState.sample
    s.pendingAlert = "Restart?"
    store.start()
    fake.emit(.connected, s)
    #expect(store.controlsEnabled == false)
    store.send(.setNoiseMode(.off))
    store.send(.answerAlert(accept: false))
    #expect(fake.sent == [.answerAlert(accept: false)])
}

@MainActor @Test func statusTextCoversEveryLinkState() {
    let fake = FakeController()
    let store = HeadphoneStore(controller: fake)
    store.start()
    #expect(store.statusText == "Connecting...")
    fake.emit(.bluetoothDenied, nil)
    #expect(store.statusText == "Bluetooth access is off for XM6Menu. Turn it on in System Settings > Privacy & Security > Bluetooth.")
    fake.emit(.headphonesNotFound, nil)
    #expect(store.statusText == "No WH-1000XM6 is paired with this Mac.")
    fake.emit(.notConnectedToThisMac(reason: nil), nil)
    #expect(store.statusText == "Not connected to this Mac")
    #expect(store.showsConnectButton)
    fake.emit(.notConnectedToThisMac(reason: "Headphones not reachable. Are they switched on?"), nil)
    #expect(store.statusText == "Headphones not reachable. Are they switched on?")
    fake.emit(.connecting, nil)
    #expect(store.statusText == "Connecting...")
    #expect(store.showsConnectButton == false)
    fake.emit(.failed("timeout"), nil)
    #expect(store.statusText == "Connection problem: timeout. Retrying...")
    fake.emit(.yielded, nil)
    #expect(store.statusText == "Another device took control of the headphones.")
    fake.emit(.connected, .sample)
    #expect(store.statusText == nil)
}

@MainActor @Test func losingTheLinkClearsTheState() {
    let (fake, store) = connectedStore()
    fake.emit(.notConnectedToThisMac(reason: nil), nil)
    #expect(store.state == nil)
}

@MainActor @Test func yieldingKeepsTheLastKnownStateButDisablesControls() {
    let (fake, store) = connectedStore()
    fake.emit(.yielded, nil)
    #expect(store.state == .sample)
    #expect(store.controlsEnabled == false)
    #expect(store.showsReconnectButton)
    store.send(.setNoiseMode(.off))
    #expect(fake.sent == [])
    #expect(store.state?.noise?.mode == .cancelling)
}

@MainActor @Test func reconnectIsOnlySentWhileYielded() {
    let (fake, store) = connectedStore()
    store.send(.reconnect)
    #expect(fake.sent == [])
    fake.emit(.yielded, nil)
    store.send(.reconnect)
    #expect(fake.sent == [.reconnect])
    fake.emit(.connecting, nil)
    #expect(store.state == .sample)
    #expect(store.showsReconnectButton == false)
}

@MainActor @Test func openingThePanelIsReportedToTheController() {
    let (fake, store) = connectedStore()
    store.panelDidOpen()
    #expect(fake.panelOpenCount == 1)
}

@MainActor @Test func onlyMissingHeadphonesCountAsUnreachable() {
    let fake = FakeController()
    let store = HeadphoneStore(controller: fake)
    store.start()
    #expect(store.isUnreachable == false)
    fake.emit(.notConnectedToThisMac(reason: nil), nil)
    #expect(store.isUnreachable)
    fake.emit(.failed("x"), nil)
    #expect(store.isUnreachable)
    fake.emit(.yielded, nil)
    #expect(store.isUnreachable == false)
    fake.emit(.connected, .sample)
    #expect(store.isUnreachable == false)
}

@MainActor @Test func onlyListedHeadsetsMayBeSelected() {
    let fake = FakeController()
    let store = HeadphoneStore(controller: fake)
    store.start()
    let studio = HeadsetChoice(id: "AA:BB:CC:DD:EE:FF", name: "Studio")
    fake.emit(.chooseHeadset([studio]), nil)
    #expect(store.isUnreachable)
    #expect(!store.controlsEnabled)
    store.send(.connectToThisMac)
    store.send(.selectHeadset("unknown"))
    store.send(.selectHeadset(studio.id))
    #expect(fake.sent == [.selectHeadset(studio.id)])
}

@MainActor @Test func staleAlertAnswersAreDropped() {
    let (fake, store) = connectedStore()
    store.send(.answerAlert(accept: true))
    #expect(fake.sent.isEmpty)
}
