import Foundation

/// Decides when the session must report the headset's real state again, even
/// if it looks unchanged.
///
/// The panel shows a setting as changed the moment the user clicks. If the
/// headset refuses the change, or accepts the command and does nothing, no
/// report would ever correct the panel. So every write is followed by one
/// unconditional report: at once when the write was refused, otherwise after
/// a short delay that leaves the headset time to apply it.
struct RepublishSchedule {
    static let settleDelay: TimeInterval = 1.5

    private var isDueNow = false
    private var settleDeadline: Date?

    mutating func writeStaged(at now: Date) {
        settleDeadline = now.addingTimeInterval(Self.settleDelay)
    }

    mutating func writeRejected() {
        isDueNow = true
    }

    /// True when a report is due; the due report is then considered taken.
    mutating func takeIfDue(at now: Date) -> Bool {
        if isDueNow {
            isDueNow = false
            return true
        }
        if let settleDeadline, now >= settleDeadline {
            self.settleDeadline = nil
            return true
        }
        return false
    }

    mutating func reset() {
        isDueNow = false
        settleDeadline = nil
    }
}
