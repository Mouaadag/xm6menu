import Foundation
import Testing
import HeadphoneKit

private func scratchFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("xm6menu-lock-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

private func isAcquired(_ outcome: InstanceLock.Outcome) -> Bool {
    if case .acquired = outcome { return true }
    return false
}

@Test func theFirstCopyTakesTheLock() throws {
    let file = try scratchFolder().appendingPathComponent("instance.lock")

    let first = InstanceLock.acquire(at: file)

    #expect(isAcquired(first))
}

@Test func aSecondCopyIsToldThatAnotherOneHoldsTheLock() throws {
    let file = try scratchFolder().appendingPathComponent("instance.lock")
    let first = InstanceLock.acquire(at: file)
    #expect(isAcquired(first))

    let second = InstanceLock.acquire(at: file)

    guard case .heldByAnother = second else {
        Issue.record("expected heldByAnother, got \(second)")
        return
    }
}

@Test func theLockIsFreeAgainOnceItsHolderIsGone() throws {
    let file = try scratchFolder().appendingPathComponent("instance.lock")
    do {
        let first = InstanceLock.acquire(at: file)
        #expect(isAcquired(first))
    }

    let next = InstanceLock.acquire(at: file)

    #expect(isAcquired(next))
}

@Test func theFolderOfTheLockIsCreatedWhenMissing() throws {
    let file = try scratchFolder()
        .appendingPathComponent("not-there-yet", isDirectory: true)
        .appendingPathComponent("instance.lock")

    let outcome = InstanceLock.acquire(at: file)

    #expect(isAcquired(outcome))
}

@Test func aLockThatCannotBeCreatedIsReportedAsUnavailableNotAsHeld() throws {
    // The parent of the lock is a plain file, so the lock cannot exist.
    let blocker = try scratchFolder().appendingPathComponent("plain-file")
    try Data("x".utf8).write(to: blocker)
    let file = blocker.appendingPathComponent("instance.lock")

    let outcome = InstanceLock.acquire(at: file)

    guard case .unavailable = outcome else {
        Issue.record("expected unavailable, got \(outcome)")
        return
    }
}
