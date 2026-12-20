import Foundation
import HeadphoneKit
import Testing
@testable import MDRBridge

@MainActor
private final class FakeLink: LinkWatching {
    var headsetAddress: String? = "AA:BB:CC:DD:EE:FF"
    var thisMacAddress: String? = "11:22:33:44:55:66"
    var linkIsUp = true
    private(set) var openLinkCount = 0
    private(set) var startCount = 0
    private(set) var recheckCount = 0
    private(set) var selections: [String?] = []
    let emit: @MainActor (BluetoothPresence.Event) -> Void

    init(emit: @escaping @MainActor (BluetoothPresence.Event) -> Void) {
        self.emit = emit
    }

    func start() { startCount += 1 }
    func openLink() { openLinkCount += 1 }
    func findHeadset(selectedID: String?) { selections.append(selectedID) }
    func confirmLinkIsUp() -> Bool { linkIsUp }
    func recheckAccess() { recheckCount += 1 }
}

@MainActor
private final class TestClock {
    var now = Date(timeIntervalSince1970: 1_000_000)
}

/// Only touched from the main thread in these tests.
private final class FakeSession: ControlSession, @unchecked Sendable {
    var opened: [Int] = []
    var closeCount = 0
    var applied: [HeadphoneIntent] = []
    var refreshCount = 0
    let report: @Sendable (Int, MDRSession.Update) -> Void

    init(report: @escaping @Sendable (Int, MDRSession.Update) -> Void) {
        self.report = report
    }

    func open(macAddress: String, thisMacAddress: String?, token: Int) { opened.append(token) }
    func close() { closeCount += 1 }
    func apply(_ intent: HeadphoneIntent) { applied.append(intent) }
    func refresh() { refreshCount += 1 }
}

@MainActor
private final class Rig {
    let controller: MDRHeadphoneController
    private(set) var link: FakeLink!
    private(set) var session: FakeSession!
    private(set) var links: [LinkState] = []
    private(set) var state: HeadphoneState?
    let clock = TestClock()

    init() {
        var madeLink: FakeLink?
        var madeSession: FakeSession?
        let clock = self.clock
        controller = MDRHeadphoneController(
            now: { clock.now },
            makeLink: { emit in
                let link = FakeLink(emit: emit)
                madeLink = link
                return link
            },
            makeSession: { report in
                let session = FakeSession(report: report)
                madeSession = session
                return session
            }
        )
        controller.onChange = { [unowned self] link, state in
            self.links.append(link)
            self.state = state
        }
        controller.start()
        link = madeLink
        session = madeSession
    }

    /// Lets the updates the session posted to the main queue arrive.
    func settle() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { done.resume() }
        }
    }

    func connect() async {
        link.emit(.linkUp)
        session.report(session.opened.last ?? -1, .ready(.minimal))
        await settle()
    }
}

extension HeadphoneState {
    fileprivate static var minimal: HeadphoneState {
        HeadphoneState(
            modelName: "WH-1000XM6", batteryPercent: 50, isCharging: false, noise: nil, listening: nil,
            equalizer: nil, devices: nil, connection: nil, canPowerOff: true, pendingAlert: nil)
    }
}

@MainActor @Test func aLinkThatComesUpOpensOneSessionAndPublishesItsState() async {
    let rig = Rig()
    await rig.connect()
    #expect(rig.session.opened.count == 1)
    #expect(rig.links.last == .connected)
    #expect(rig.state == .minimal)
}

// The Bluetooth backend would open the link by itself when asked for a
// control channel on a headset that is gone.
@MainActor @Test func noSessionIsOpenedWhenTheLinkTurnsOutToBeDown() async {
    let rig = Rig()
    rig.link.emit(.linkDown)
    rig.link.linkIsUp = false
    rig.link.emit(.didWake(linkUp: true))
    await rig.settle()
    #expect(rig.session.opened.isEmpty)
    #expect(rig.links.last == .notConnectedToThisMac(reason: nil))
    #expect(rig.link.openLinkCount == 0)
}

@MainActor @Test func reopeningAfterAYieldChecksTheLinkFirst() async {
    let rig = Rig()
    await rig.connect()
    rig.session.report(rig.session.opened[0], .closedByHeadset)
    await rig.settle()
    #expect(rig.links.last == .yielded)

    rig.link.linkIsUp = false
    rig.controller.panelDidOpen()
    await rig.settle()
    #expect(rig.session.opened.count == 1)
    #expect(rig.links.last == .notConnectedToThisMac(reason: nil))
}

@MainActor @Test func afterYieldingOnlyOpeningThePanelReopensTheSession() async {
    let rig = Rig()
    await rig.connect()
    rig.session.report(rig.session.opened[0], .closedByHeadset)
    await rig.settle()
    #expect(rig.links.last == .yielded)
    #expect(rig.session.opened.count == 1)

    rig.controller.panelDidOpen()
    #expect(rig.session.opened.count == 2)
    #expect(rig.links.last == .connecting)
}

@MainActor @Test func reportsFromASessionThatWasClosedAreIgnored() async {
    let rig = Rig()
    await rig.connect()
    let oldToken = rig.session.opened[0]
    rig.link.emit(.linkDown)
    rig.session.report(oldToken, .ready(.minimal))
    rig.session.report(oldToken, .failed("late"))
    await rig.settle()
    #expect(rig.links.last == .notConnectedToThisMac(reason: nil))
    #expect(rig.state == nil)
}

@MainActor @Test func settingsReachTheSessionOnlyWhileConnected() async {
    let rig = Rig()
    rig.controller.send(.setNoiseMode(.off))
    #expect(rig.session.applied.isEmpty)
    await rig.connect()
    rig.controller.send(.setNoiseMode(.off))
    #expect(rig.session.applied == [.setNoiseMode(.off)])
}

@MainActor @Test func connectToThisMacIsTheOnlyThingThatOpensTheLink() async {
    let rig = Rig()
    rig.link.emit(.linkDown)
    rig.controller.panelDidOpen()
    #expect(rig.link.openLinkCount == 0)
    rig.controller.send(.connectToThisMac)
    #expect(rig.link.openLinkCount == 1)
}

@MainActor @Test func openingThePanelWhileConnectedRefreshesWithoutReopening() async {
    let rig = Rig()
    await rig.connect()
    rig.controller.panelDidOpen()
    #expect(rig.session.refreshCount == 1)
    #expect(rig.session.opened.count == 1)
}

// The headset closes the session when it powers off. That is this app's own
// doing, not another device taking control.
@MainActor @Test func poweringOffIsNotReportedAsAnotherDeviceTakingControl() async {
    let rig = Rig()
    await rig.connect()
    rig.controller.send(.powerOff)
    rig.session.report(rig.session.opened.last ?? -1, .closureRequested)
    rig.session.report(rig.session.opened.last ?? -1, .closedByHeadset)
    await rig.settle()
    #expect(rig.links.last == .connecting)
    #expect(!rig.links.contains(.yielded))
}

@MainActor @Test func acceptingARestartIsNotReportedAsAnotherDeviceTakingControl() async {
    let rig = Rig()
    await rig.connect()
    rig.controller.send(.answerAlert(accept: true))
    rig.session.report(rig.session.opened.last ?? -1, .closureRequested)
    rig.session.report(rig.session.opened.last ?? -1, .closedByHeadset)
    await rig.settle()
    #expect(rig.links.last == .connecting)
}

@MainActor @Test func decliningAHeadsetQuestionStillYieldsToAnotherDevice() async {
    let rig = Rig()
    await rig.connect()
    rig.controller.send(.answerAlert(accept: false))
    rig.session.report(rig.session.opened.last ?? -1, .closedByHeadset)
    await rig.settle()
    #expect(rig.links.last == .yielded)
}

@MainActor @Test func aClosureLongAfterARequestStillYieldsToAnotherDevice() async {
    let rig = Rig()
    await rig.connect()
    rig.controller.send(.answerAlert(accept: true))
    rig.session.report(rig.session.opened.last ?? -1, .closureRequested)
    await rig.settle()
    rig.clock.now += 60
    rig.session.report(rig.session.opened.last ?? -1, .closedByHeadset)
    await rig.settle()
    #expect(rig.links.last == .yielded)
}

// The panel tells the user to grant Bluetooth access in System Settings;
// coming back to the panel must notice that they did.
@MainActor @Test func openingThePanelWhileBluetoothIsDeniedChecksAccessAgain() {
    let rig = Rig()
    rig.link.emit(.denied)
    rig.controller.panelDidOpen()
    #expect(rig.link.recheckCount == 1)
}

@MainActor @Test func accessIsNotCheckedAgainWhenItWasNeverDenied() async {
    let rig = Rig()
    await rig.connect()
    rig.controller.panelDidOpen()
    #expect(rig.link.recheckCount == 0)
}

@MainActor @Test func ordinaryConfirmationsAndRejectedCommandsStillYield() async {
    for intent in [HeadphoneIntent.answerAlert(accept: true), .powerOff] {
        let rig = Rig()
        await rig.connect()
        rig.controller.send(intent)
        // No closureRequested from the session.
        rig.session.report(rig.session.opened.last ?? -1, .closedByHeadset)
        await rig.settle()
        #expect(rig.links.last == .yielded)
    }
}

@MainActor @Test func choosingARenamedHeadsetNeverCreatesAnAudioLink() {
    let rig = Rig()
    let renamed = HeadsetChoice(id: "AA:BB:CC:DD:EE:FF", name: "Studio")
    rig.link.emit(.notPaired([renamed]))
    #expect(rig.links.last == .chooseHeadset([renamed]))
    rig.controller.send(.selectHeadset("unknown"))
    #expect(rig.link.selections.isEmpty)
    rig.controller.send(.selectHeadset(renamed.id))
    #expect(rig.link.selections == [renamed.id])
    #expect(rig.link.openLinkCount == 0)
    #expect(rig.session.opened.isEmpty)
    rig.link.emit(.linkDown)
    rig.controller.send(.selectHeadset(renamed.id))
    #expect(rig.link.selections.count == 1)
    #expect(rig.link.openLinkCount == 0)
}

@MainActor @Test func openingThePanelRefreshesMissingHeadphones() {
    let rig = Rig()
    rig.link.emit(.notPaired([]))
    #expect(rig.links.last == .headphonesNotFound)
    rig.controller.panelDidOpen()
    #expect(rig.link.selections == [nil])
}
