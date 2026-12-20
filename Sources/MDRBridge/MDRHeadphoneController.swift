import Foundation
import HeadphoneKit

/// What the controller needs from the Bluetooth presence watcher.
@MainActor
protocol LinkWatching: AnyObject {
    var headsetAddress: String? { get }
    var thisMacAddress: String? { get }
    func start()
    func openLink()
    func findHeadset(selectedID: String?)
    /// Asks the system right now whether the Bluetooth link is up.
    func confirmLinkIsUp() -> Bool
    /// Reads the Bluetooth permission again, after it was denied: the user
    /// may have granted it in System Settings since.
    func recheckAccess()
}

/// What the controller needs from a control session.
protocol ControlSession: AnyObject, Sendable {
    func open(macAddress: String, thisMacAddress: String?, token: Int)
    func close()
    func apply(_ intent: HeadphoneIntent)
    func refresh()
}

/// The real headset behind `HeadphoneControlling`: wires the Bluetooth
/// presence watcher and the control session to the link state machine, which
/// makes every decision.
@MainActor
public final class MDRHeadphoneController: HeadphoneControlling {
    typealias LinkFactory = (@escaping @MainActor (BluetoothPresence.Event) -> Void) -> any LinkWatching
    typealias SessionFactory = (@escaping @Sendable (Int, MDRSession.Update) -> Void) -> any ControlSession

    public var onChange: (@MainActor (LinkState, HeadphoneState?) -> Void)?

    /// How long after power off or a confirmed restart a
    /// closure by the headset counts as this app's own doing.
    private static let expectedClosureWindow: TimeInterval = 15

    private let now: () -> Date
    private let makeLink: LinkFactory
    private let makeSession: SessionFactory
    private var expectsClosureUntil: Date?
    private var machine = LinkStateMachine()
    private var link: (any LinkWatching)?
    private var session: (any ControlSession)?
    private var state: HeadphoneState?
    /// Identifies the session currently wanted; updates carrying an older
    /// token come from a session that was closed since, and are dropped.
    private var sessionToken = 0
    private var retryTask: Task<Void, Never>?
    private var pendingEvents: [LinkEvent] = []
    private var isHandlingEvents = false

    public convenience init(deviceName: String = "WH-1000XM6") {
        self.init(
            makeLink: { BluetoothPresence(deviceName: deviceName, onEvent: $0) },
            makeSession: { MDRSession(onUpdate: $0) }
        )
    }

    init(
        now: @escaping () -> Date = { Date() },
        makeLink: @escaping LinkFactory, makeSession: @escaping SessionFactory
    ) {
        self.now = now
        self.makeLink = makeLink
        self.makeSession = makeSession
    }

    public func start() {
        guard link == nil else { return }
        let link = makeLink { [weak self] event in
            self?.receive(event)
        }
        self.link = link
        session = makeSession { [weak self] token, update in
            // DispatchQueue.main keeps the updates in order.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.receive(update, token: token) }
            }
        }
        publish()
        link.start()
    }

    public func send(_ intent: HeadphoneIntent) {
        switch intent {
        case .selectHeadset(let id):
            guard case .chooseHeadset(let choices) = machine.state,
                choices.contains(where: { $0.id == id }) else { return }
            link?.findHeadset(selectedID: id)
        case .connectToThisMac:
            handle(.userRequestedConnect)
        case .reconnect:
            handle(.userRequestedReconnect)
        default:
            guard machine.state == .connected else { return }
            session?.apply(intent)
        }
    }

    public func panelDidOpen() {
        if machine.state == .connected {
            // The headset does not push every value by itself (battery).
            session?.refresh()
        } else {
            switch machine.state {
            case .bluetoothDenied: link?.recheckAccess()
            case .headphonesNotFound, .chooseHeadset: link?.findHeadset(selectedID: nil)
            default: break
            }
            handle(.panelOpened)
        }
    }

    // MARK: - Inputs

    private func receive(_ event: BluetoothPresence.Event) {
        switch event {
        case .denied: handle(.bluetoothDenied)
        case .notPaired(let choices):
            handle(choices.isEmpty ? .deviceNotPaired : .chooseHeadset(choices))
        case .linkUp: handle(.deviceLinkUp)
        case .linkDown: handle(.deviceLinkDown)
        case .linkOpenFailed: handle(.linkOpenFailed)
        case .willSleep: handle(.systemWillSleep)
        case .didWake(let linkUp): handle(.systemDidWake(linkUp: linkUp))
        }
    }

    private func receive(_ update: MDRSession.Update, token: Int) {
        guard token == sessionToken else { return }
        switch update {
        case .ready(let newState):
            state = newState
            handle(.sessionReady)
        case .changed(let newState):
            state = newState
            publish()
        case .failed(let message):
            handle(.sessionFailed(message))
        case .closureRequested:
            expectsClosureUntil = now().addingTimeInterval(Self.expectedClosureWindow)
        case .closedByHeadset:
            let wasRequested = expectsClosureUntil.map { now() <= $0 } ?? false
            expectsClosureUntil = nil
            handle(wasRequested ? .sessionClosedAsRequested : .sessionClosedByHeadset)
        }
    }

    // MARK: - State machine plumbing

    /// Runs an event through the state machine and carries out its effects.
    /// An effect may raise a further event; those are handled in turn, after
    /// the current one, so effects never interleave.
    private func handle(_ event: LinkEvent) {
        pendingEvents.append(event)
        guard !isHandlingEvents else { return }
        isHandlingEvents = true
        defer { isHandlingEvents = false }
        while !pendingEvents.isEmpty {
            let next = pendingEvents.removeFirst()
            for effect in machine.handle(next) {
                run(effect)
            }
        }
        publish()
    }

    private func run(_ effect: LinkEffect) {
        switch effect {
        case .openSession:
            openSession()
        case .closeSession:
            sessionToken += 1
            session?.close()
            state = nil
        case .openLink:
            link?.openLink()
        case .scheduleRetry(let seconds):
            retryTask?.cancel()
            retryTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                self?.handle(.retryTimerFired)
            }
        case .cancelRetry:
            retryTask?.cancel()
            retryTask = nil
        }
    }

    private func openSession() {
        // Opening a control channel on a headset that macOS is no longer
        // linked to would make the system open the link itself. The app must
        // never do that on its own, so check the link at the last moment
        // instead of trusting the last notification.
        guard let link, link.confirmLinkIsUp(), let address = link.headsetAddress else {
            handle(.deviceLinkDown)
            return
        }
        // Bluetooth addresses are read here, never before macOS has granted
        // Bluetooth access: asking earlier blocks the main thread behind the
        // permission prompt.
        sessionToken += 1
        expectsClosureUntil = nil
        session?.open(macAddress: address, thisMacAddress: link.thisMacAddress, token: sessionToken)
    }

    private func publish() {
        onChange?(machine.state, machine.state == .connected ? state : nil)
    }
}
