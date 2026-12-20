import Testing
import HeadphoneKit

private func connectedMachine() -> LinkStateMachine {
    var machine = LinkStateMachine()
    _ = machine.handle(.deviceLinkUp)
    _ = machine.handle(.sessionReady)
    return machine
}

@Test func linkUpOpensASessionAndReadyConnects() {
    var m = LinkStateMachine()
    #expect(m.state == .starting)
    let opened = m.handle(.deviceLinkUp)
    #expect(opened == [.cancelRetry, .openSession])
    #expect(m.state == .connecting)
    let ready = m.handle(.sessionReady)
    #expect(ready == [])
    #expect(m.state == .connected)
}

@Test func headsetPoweredOffMidSessionClosesWithoutReopeningTheLink() {
    var m = connectedMachine()
    let failed = m.handle(.sessionFailed("no connection"))
    #expect(failed == [.closeSession, .scheduleRetry(seconds: 2)])
    let down = m.handle(.deviceLinkDown)
    #expect(down == [.closeSession, .cancelRetry])
    #expect(m.state == .notConnectedToThisMac(reason: nil))
    let lateTimer = m.handle(.retryTimerFired)
    #expect(lateTimer == [])
}

@Test func retryDelaysBackOffAndReset() {
    var m = LinkStateMachine()
    _ = m.handle(.deviceLinkUp)
    var delays: [Int] = []
    for _ in 0..<7 {
        if case .scheduleRetry(let seconds)? = m.handle(.sessionFailed("x")).last { delays.append(seconds) }
        _ = m.handle(.retryTimerFired)
    }
    #expect(delays == [2, 4, 8, 16, 30, 30, 30])
    _ = m.handle(.sessionReady)
    _ = m.handle(.sessionFailed("x"))
    #expect(m.state == .failed("x"))
    let retry = m.handle(.retryTimerFired)
    #expect(retry == [.openSession])
    _ = m.handle(.sessionReady)
    let afterReset = m.handle(.sessionFailed("y"))
    #expect(afterReset == [.closeSession, .scheduleRetry(seconds: 2)])
}

@Test func onlyAnExplicitUserRequestOpensTheLink() {
    let everyOtherEvent: [LinkEvent] = [
        .bluetoothDenied, .deviceNotPaired, .deviceLinkUp, .deviceLinkDown,
        .sessionReady, .sessionFailed("x"), .sessionClosedByHeadset, .retryTimerFired,
        .panelOpened, .userRequestedReconnect, .linkOpenFailed,
        .systemWillSleep, .systemDidWake(linkUp: true), .systemDidWake(linkUp: false),
    ]
    for first in everyOtherEvent {
        for second in everyOtherEvent {
            var m = LinkStateMachine()
            let effects = m.handle(first) + m.handle(second)
            #expect(!effects.contains(.openLink))
        }
    }
    var m = LinkStateMachine()
    _ = m.handle(.deviceLinkDown)
    let requested = m.handle(.userRequestedConnect)
    #expect(requested == [.openLink])
    #expect(m.state == .connecting)
}

@Test func failedLinkOpenExplainsWhy() {
    var m = LinkStateMachine()
    _ = m.handle(.deviceLinkDown)
    _ = m.handle(.userRequestedConnect)
    _ = m.handle(.linkOpenFailed)
    #expect(m.state == .notConnectedToThisMac(reason: "Headphones not reachable. Are they switched on?"))
}

@Test func deniedBluetoothIsAStateOfItsOwn() {
    var m = LinkStateMachine()
    let denied = m.handle(.bluetoothDenied)
    #expect(denied == [.closeSession, .cancelRetry])
    #expect(m.state == .bluetoothDenied)
    let request = m.handle(.userRequestedConnect)
    #expect(request == [])
}

@Test func sleepClosesAndWakeReopensOnlyIfTheLinkIsBack() {
    var m = connectedMachine()
    let sleep = m.handle(.systemWillSleep)
    #expect(sleep == [.closeSession, .cancelRetry])
    let wakeWithoutLink = m.handle(.systemDidWake(linkUp: false))
    #expect(wakeWithoutLink == [])
    #expect(m.state == .notConnectedToThisMac(reason: nil))
    let wakeWithLink = m.handle(.systemDidWake(linkUp: true))
    #expect(wakeWithLink == [.cancelRetry, .openSession])
}

@Test func unpairedHeadsetIsReported() {
    var m = LinkStateMachine()
    _ = m.handle(.deviceNotPaired)
    #expect(m.state == .headphonesNotFound)
}

// The headset accepts one control session at a time; the last one wins.

@Test func whenAnotherDeviceTakesControlTheMacYieldsWithoutRetrying() {
    var m = connectedMachine()
    let closed = m.handle(.sessionClosedByHeadset)
    #expect(closed == [.closeSession, .cancelRetry])
    #expect(m.state == .yielded)
    let timer = m.handle(.retryTimerFired)
    #expect(timer == [])
    #expect(m.state == .yielded)
}

@Test func openingThePanelTakesControlBack() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    let opened = m.handle(.panelOpened)
    #expect(opened == [.openSession])
    #expect(m.state == .connecting)
}

@Test func theReconnectButtonTakesControlBack() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    let reconnect = m.handle(.userRequestedReconnect)
    #expect(reconnect == [.openSession])
    #expect(m.state == .connecting)
}

@Test func openingThePanelDoesNothingOutsideTheYieldedState() {
    var connected = connectedMachine()
    let whileConnected = connected.handle(.panelOpened)
    #expect(whileConnected == [])
    #expect(connected.state == .connected)

    var down = LinkStateMachine()
    _ = down.handle(.deviceLinkDown)
    let whileDown = down.handle(.panelOpened)
    #expect(whileDown == [])
    #expect(down.state == .notConnectedToThisMac(reason: nil))
}

@Test func beingKickedWhileConnectingAlsoYields() {
    var m = LinkStateMachine()
    _ = m.handle(.deviceLinkUp)
    _ = m.handle(.sessionClosedByHeadset)
    #expect(m.state == .yielded)
}

@Test func headsetPoweringOffAfterYieldingIsNotConnected() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    let down = m.handle(.deviceLinkDown)
    #expect(down == [.closeSession, .cancelRetry])
    #expect(m.state == .notConnectedToThisMac(reason: nil))
    let up = m.handle(.deviceLinkUp)
    #expect(up == [.cancelRetry, .openSession])
}

@Test func aLateLinkFailureDoesNotUndoASuccessfulConnection() {
    var m = LinkStateMachine()
    _ = m.handle(.deviceLinkDown)
    _ = m.handle(.userRequestedConnect)
    _ = m.handle(.deviceLinkUp)
    let late = m.handle(.linkOpenFailed)
    #expect(late == [])
    #expect(m.state == .connecting)
    _ = m.handle(.sessionReady)
    _ = m.handle(.linkOpenFailed)
    #expect(m.state == .connected)
}

// Sleep and wake say nothing about Bluetooth access or pairing.

@Test func sleepAndWakeDoNotEraseBluetoothDenied() {
    var m = LinkStateMachine()
    _ = m.handle(.bluetoothDenied)
    for event in [LinkEvent.systemWillSleep, .systemDidWake(linkUp: false), .systemDidWake(linkUp: true)] {
        let effects = m.handle(event)
        #expect(effects == [])
        #expect(m.state == .bluetoothDenied)
    }
}

@Test func sleepAndWakeDoNotEraseHeadphonesNotFound() {
    var m = LinkStateMachine()
    _ = m.handle(.deviceNotPaired)
    for event in [LinkEvent.systemWillSleep, .systemDidWake(linkUp: false), .systemDidWake(linkUp: true)] {
        let effects = m.handle(event)
        #expect(effects == [])
        #expect(m.state == .headphonesNotFound)
    }
}

@Test func sleepBeforeTheFirstBluetoothReportKeepsStarting() {
    var m = LinkStateMachine()
    _ = m.handle(.systemWillSleep)
    _ = m.handle(.systemDidWake(linkUp: false))
    #expect(m.state == .starting)
}

@Test func grantingBluetoothAccessLaterLeavesTheDeniedState() {
    var m = LinkStateMachine()
    _ = m.handle(.bluetoothDenied)
    let effects = m.handle(.deviceLinkUp)
    #expect(effects == [.cancelRetry, .openSession])
    #expect(m.state == .connecting)
}

// Having yielded to another device, the Mac must not take control back just
// because it slept and woke up.
@Test func sleepAndWakeKeepTheYield() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    let sleep = m.handle(.systemWillSleep)
    #expect(sleep == [])
    #expect(m.state == .yielded)
    let wake = m.handle(.systemDidWake(linkUp: true))
    #expect(wake == [])
    #expect(m.state == .yielded)
}

@Test func wakingWithoutTheHeadsetAfterYieldingIsNotConnected() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    _ = m.handle(.systemWillSleep)
    _ = m.handle(.systemDidWake(linkUp: false))
    #expect(m.state == .notConnectedToThisMac(reason: nil))
}

@Test func aRepeatedLinkUpReportDoesNotTakeControlBack() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    let effects = m.handle(.deviceLinkUp)
    #expect(effects == [])
    #expect(m.state == .yielded)
}

// Power off, or a setting that restarts the headset: the headset closes the
// session because this app asked for it, not because another device took over.
@Test func aClosureTheAppAskedForReconnectsInsteadOfYielding() {
    var m = connectedMachine()
    let closed = m.handle(.sessionClosedAsRequested)
    #expect(closed == [.closeSession, .scheduleRetry(seconds: 3)])
    #expect(m.state == .connecting)
    let retry = m.handle(.retryTimerFired)
    #expect(retry == [.openSession])
    #expect(m.state == .connecting)
}

@Test func afterARequestedClosureTheHeadsetGoingAwayIsNotConnected() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedAsRequested)
    let down = m.handle(.deviceLinkDown)
    #expect(down == [.closeSession, .cancelRetry])
    #expect(m.state == .notConnectedToThisMac(reason: nil))
    let lateTimer = m.handle(.retryTimerFired)
    #expect(lateTimer == [])
}

@Test func aRetryTimerDoesNothingWhileASessionIsAlreadyOpening() {
    var m = LinkStateMachine()
    _ = m.handle(.deviceLinkUp)
    let effects = m.handle(.retryTimerFired)
    #expect(effects == [])
    #expect(m.state == .connecting)
}

@Test func linkChangesDuringSleepCannotTakeControlFromThePhone() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    _ = m.handle(.systemWillSleep)
    for event in [LinkEvent.deviceLinkDown, .deviceLinkUp, .panelOpened, .deviceLinkDown] {
        #expect(m.handle(event).isEmpty)
        #expect(m.state == .yielded)
    }
    #expect(m.handle(.systemDidWake(linkUp: true)).isEmpty)
    #expect(m.state == .yielded)
    #expect(m.handle(.panelOpened) == [.openSession])
}

@Test func lateBluetoothRecoveryAfterWakePreservesTheYield() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    _ = m.handle(.systemWillSleep)
    _ = m.handle(.systemDidWake(linkUp: false))
    #expect(m.handle(.deviceLinkUp).isEmpty)
    #expect(m.state == .yielded)
    #expect(m.handle(.userRequestedReconnect) == [.openSession])
}

@Test func explicitConnectAfterWakeOverridesTheYield() {
    var m = connectedMachine()
    _ = m.handle(.sessionClosedByHeadset)
    _ = m.handle(.systemWillSleep)
    _ = m.handle(.systemDidWake(linkUp: false))
    #expect(m.handle(.userRequestedConnect) == [.openLink])
    #expect(m.handle(.deviceLinkUp) == [.cancelRetry, .openSession])
}

@Test func ordinaryWakeOpensJustOneSession() {
    var m = connectedMachine()
    _ = m.handle(.systemWillSleep)
    #expect(m.handle(.deviceLinkUp).isEmpty)
    #expect(m.handle(.systemDidWake(linkUp: true)) == [.cancelRetry, .openSession])
    #expect(m.handle(.deviceLinkUp).isEmpty)
    _ = m.handle(.sessionReady)
    #expect(m.handle(.deviceLinkUp).isEmpty)
    #expect(m.state == .connected)
}
