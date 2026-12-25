import Foundation

/// A lock that only one running copy of the app can hold at a time.
///
/// The headset accepts a single control session: two copies of the app would
/// keep taking it from each other. The lock is an advisory lock on a file. The
/// system releases it when its holder exits, however it exits, so a crash
/// never leaves it behind.
public final class InstanceLock: Sendable {
    public enum Outcome: Sendable {
        /// This copy holds the lock for as long as the value is kept alive.
        case acquired(InstanceLock)
        /// Another running copy holds it.
        case heldByAnother
        /// The lock file could not be created or locked. Nothing says that
        /// another copy is running.
        case unavailable
    }

    private let descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    deinit {
        close(descriptor)
    }

    public static func acquire(at file: URL) -> Outcome {
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Not inherited by child processes: a helper must not keep the lock
        // alive after the app is gone.
        let descriptor = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return .unavailable }
        if flock(descriptor, LOCK_EX | LOCK_NB) == 0 {
            return .acquired(InstanceLock(descriptor: descriptor))
        }
        let reason = errno
        close(descriptor)
        return reason == EWOULDBLOCK ? .heldByAnother : .unavailable
    }
}
