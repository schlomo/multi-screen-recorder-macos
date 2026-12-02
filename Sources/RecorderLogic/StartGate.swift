import Synchronization

/// When the recording's files start (D94): no file starts before the
/// start, the first moment every source expected at the recording's start
/// has delivered and `minimum` has passed, at the latest `maximum`. What a
/// source delivers before it is not recorded; a source expected once the
/// start is decided joins as a late source does. Times are nanoseconds
/// from t0 on the shared clock.
public final class StartGate: Sendable {
    public let minimum: Int64
    public let maximum: Int64
    private let state = Mutex(State())

    private struct State {
        var expected: Set<Int> = []
        var nextSource = 0
        var latestDelivery: Int64 = 0
        var start: Int64?
    }

    /// A gate whose start is t0: every source starts at its own first tick.
    public static let open = StartGate(minimum: .zero, maximum: .zero)

    public init(minimum: Duration = RecorderValues.startMinimum, maximum: Duration = RecorderValues.startMaximum) {
        self.minimum = minimum.nanoseconds
        self.maximum = maximum.nanoseconds
        if maximum == .zero { state.withLock { $0.start = 0 } }
    }

    /// A source to wait for, nil once the start is decided.
    public func expect() -> Int? {
        state.withLock { state in
            guard state.start == nil else { return nil }
            defer { state.nextSource += 1 }
            state.expected.insert(state.nextSource)
            return state.nextSource
        }
    }

    /// The start, nil while it is not decided; `source` delivered at `now`, nil for a source not waited for.
    public func start(delivered source: Int?, at now: Int64) -> Int64? {
        state.withLock { state in
            if let start = state.start { return start }
            if let source, state.expected.remove(source) != nil { state.latestDelivery = max(state.latestDelivery, now) }
            if state.expected.isEmpty, now >= minimum {
                state.start = min(max(minimum, state.latestDelivery), maximum)
            } else if now >= maximum {
                state.start = maximum
            }
            return state.start
        }
    }
}
