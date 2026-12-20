import HeadphoneKit

/// Stands in for the real headset behind the HeadphoneControlling protocol.
@MainActor
final class FakeController: HeadphoneControlling {
    var onChange: (@MainActor (LinkState, HeadphoneState?) -> Void)?
    private(set) var sent: [HeadphoneIntent] = []
    private(set) var startCount = 0
    private(set) var panelOpenCount = 0

    func start() { startCount += 1 }
    func send(_ intent: HeadphoneIntent) { sent.append(intent) }
    func panelDidOpen() { panelOpenCount += 1 }

    /// Simulates a report coming from the headset side.
    func emit(_ link: LinkState, _ state: HeadphoneState?) { onChange?(link, state) }
}
