/// What the UI needs from "the headset", whoever implements it. The real
/// implementation lives in MDRBridge; tests use a fake.
@MainActor
public protocol HeadphoneControlling: AnyObject {
    /// Called on every change of link state or headset state. `state` is nil
    /// when there is no current reading from the headset.
    var onChange: (@MainActor (LinkState, HeadphoneState?) -> Void)? { get set }
    func start()
    func send(_ intent: HeadphoneIntent)
    /// The user opened the panel: the moment to take the control session back
    /// if another device had taken it.
    func panelDidOpen()
}
