/// Something that happened to the link with the headset.
public enum LinkEvent: Equatable, Sendable {
    case bluetoothDenied
    case deviceNotPaired
    case chooseHeadset([HeadsetChoice])
    /// macOS gained or lost its Bluetooth link to the headset.
    case deviceLinkUp
    case deviceLinkDown
    case sessionReady
    case sessionFailed(String)
    /// The headset closed our control session: another device took control.
    case sessionClosedByHeadset
    /// The headset closed our control session right after this app asked for
    /// something that makes it do so: power off, or a setting that restarts it.
    case sessionClosedAsRequested
    case retryTimerFired
    case panelOpened
    case userRequestedReconnect
    case userRequestedConnect
    case linkOpenFailed
    case systemWillSleep
    case systemDidWake(linkUp: Bool)
}

/// Something the controller must do in response.
public enum LinkEffect: Equatable, Sendable {
    case openSession
    case closeSession
    /// Ask macOS to connect the headset. Only ever produced by an explicit
    /// user request: the app never pulls the headset to this Mac on its own.
    case openLink
    case scheduleRetry(seconds: Int)
    case cancelRetry
}

/// Decides, from events alone, what state the link is in and what to do next.
/// It holds no timers and touches no Bluetooth API, so every rule is testable.
public struct LinkStateMachine: Sendable {
    public private(set) var state: LinkState = .starting

    private static let retryDelays = [2, 4, 8, 16, 30]
    /// Time left to the headset to drop its Bluetooth link, or to restart,
    /// after a closure this app asked for.
    private static let restartDelay = 3
    private var failedAttempts = 0
    /// True between a user's connect request and its outcome.
    private var isOpeningLink = false
    /// True between a closure this app asked for and the next attempt.
    private var isRestarting = false
    private var isSleeping = false
    /// The audio link may still be coming back when macOS reports wake.
    private var yieldedBeforeWake = false

    public init() {}

    /// Before Bluetooth access is granted and the headset is found, nothing
    /// is known about the link.
    private var knowsTheHeadset: Bool {
        switch state {
        case .starting, .bluetoothDenied, .headphonesNotFound, .chooseHeadset: return false
        default: return true
        }
    }

    public mutating func handle(_ event: LinkEvent) -> [LinkEffect] {
        switch event {
        case .systemWillSleep:
            guard knowsTheHeadset else { return [] }
            isSleeping = true
            isOpeningLink = false
        case .systemDidWake:
            isSleeping = false
            guard knowsTheHeadset else { return [] }
        case .bluetoothDenied, .deviceNotPaired, .chooseHeadset:
            isSleeping = false
            isOpeningLink = false
            yieldedBeforeWake = false
        case _ where isSleeping:
            // Temporary link changes while asleep are superseded by the
            // fresh link reading at wake. Never start a session here.
            return []
        default:
            break
        }

        switch event {
        case .bluetoothDenied:
            isRestarting = false
            state = .bluetoothDenied
            return [.closeSession, .cancelRetry]

        case .deviceNotPaired:
            isRestarting = false
            state = .headphonesNotFound
            return [.closeSession, .cancelRetry]

        case .chooseHeadset(let choices):
            isRestarting = false
            state = .chooseHeadset(choices)
            return [.closeSession, .cancelRetry]

        case .deviceLinkUp, .systemDidWake(linkUp: true):
            // Having yielded to another device, the Mac stays out until the
            // user asks: a wake-up or a repeated report is not a request.
            if yieldedBeforeWake {
                yieldedBeforeWake = false
                state = .yielded
                return []
            }
            if state == .yielded || state == .connected || (state == .connecting && !isOpeningLink) {
                return []
            }
            isOpeningLink = false
            isRestarting = false
            state = .connecting
            return [.cancelRetry, .openSession]

        case .systemWillSleep where state == .yielded:
            // Nothing is open, and the yield must survive the sleep.
            return []

        case .deviceLinkDown, .systemWillSleep:
            isRestarting = false
            state = .notConnectedToThisMac(reason: nil)
            return [.closeSession, .cancelRetry]

        case .systemDidWake(linkUp: false):
            if state == .yielded { yieldedBeforeWake = true }
            isRestarting = false
            state = .notConnectedToThisMac(reason: nil)
            return []

        case .sessionReady:
            guard state == .connecting else { return [] }
            state = .connected
            failedAttempts = 0
            return []

        case .sessionFailed(let message):
            guard state == .connecting || state == .connected else { return [] }
            state = .failed(message)
            let delay = Self.retryDelays[min(failedAttempts, Self.retryDelays.count - 1)]
            failedAttempts += 1
            return [.closeSession, .scheduleRetry(seconds: delay)]

        case .sessionClosedByHeadset:
            guard state == .connecting || state == .connected else { return [] }
            // Another device took control. Taking it back now would kick that
            // device out in turn, so wait until the user asks.
            state = .yielded
            return [.closeSession, .cancelRetry]

        case .sessionClosedAsRequested:
            guard state == .connecting || state == .connected else { return [] }
            // If the headset is going away, the link drops before the retry
            // and cancels it. If it only restarted, the retry reconnects.
            state = .connecting
            isRestarting = true
            return [.closeSession, .scheduleRetry(seconds: Self.restartDelay)]

        case .retryTimerFired:
            if case .failed = state {
                // Retry after a failure.
            } else if isRestarting, state == .connecting {
                // Retry after a closure this app asked for.
            } else {
                return []
            }
            isRestarting = false
            state = .connecting
            return [.openSession]

        case .panelOpened, .userRequestedReconnect:
            guard state == .yielded else { return [] }
            state = .connecting
            return [.openSession]

        case .userRequestedConnect:
            guard case .notConnectedToThisMac = state else { return [] }
            yieldedBeforeWake = false
            state = .connecting
            isOpeningLink = true
            return [.openLink]

        case .linkOpenFailed:
            // Ignore a failure that arrives after the link came up anyway.
            guard isOpeningLink else { return [] }
            isOpeningLink = false
            state = .notConnectedToThisMac(reason: "Headphones not reachable. Are they switched on?")
            return []
        }
    }
}
