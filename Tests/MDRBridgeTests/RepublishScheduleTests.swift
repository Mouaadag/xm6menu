import Foundation
import Testing
@testable import MDRBridge

private let start = Date(timeIntervalSinceReferenceDate: 1000)
private let settle = RepublishSchedule.settleDelay

/// Asks the schedule at each offset (seconds after `start`), in order.
private func answers(_ schedule: inout RepublishSchedule, at offsets: [TimeInterval]) -> [Bool] {
    offsets.map { schedule.takeIfDue(at: start.addingTimeInterval($0)) }
}

@Test func nothingIsDueWithoutAWrite() {
    var schedule = RepublishSchedule()
    let result = answers(&schedule, at: [0, 60])
    #expect(result == [false, false])
}

@Test func aRejectedWriteIsRepublishedAtOnceAndOnlyOnce() {
    var schedule = RepublishSchedule()
    schedule.writeRejected()
    let result = answers(&schedule, at: [0, 0])
    #expect(result == [true, false])
}

@Test func anAcceptedWriteIsRepublishedAfterTheSettleDelay() {
    var schedule = RepublishSchedule()
    schedule.writeStaged(at: start)
    let result = answers(&schedule, at: [settle - 0.1, settle, settle + 5])
    #expect(result == [false, true, false])
}

@Test func aLaterWritePushesTheSettleTimeBack() {
    var schedule = RepublishSchedule()
    schedule.writeStaged(at: start)
    schedule.writeStaged(at: start.addingTimeInterval(1))
    let result = answers(&schedule, at: [settle + 0.5, settle + 1])
    #expect(result == [false, true])
}

@Test func aRejectedWriteDoesNotCancelTheCheckOfAnEarlierAcceptedOne() {
    var schedule = RepublishSchedule()
    schedule.writeStaged(at: start)
    schedule.writeRejected()
    let result = answers(&schedule, at: [0, settle])
    #expect(result == [true, true])
}

@Test func resetForgetsEverything() {
    var schedule = RepublishSchedule()
    schedule.writeStaged(at: start)
    schedule.writeRejected()
    schedule.reset()
    let result = answers(&schedule, at: [60])
    #expect(result == [false])
}
