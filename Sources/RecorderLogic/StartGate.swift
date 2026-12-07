import Synchronization

/// The common start of a recording's files (D94): the first moment every
/// source expected before it has delivered and `minimum` has passed, at the
/// latest `maximum`. No file starts before it, and what a source delivers
/// before it is not recorded; a source expected once it is decided starts
/// its file at its own first tick. Times are nanoseconds from t0 on the
/// shared clock.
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

    /// A gate whose common start is t0: every source starts its file at its own first tick.
    public static let open = StartGate(minimum: .zero, maximum: .zero)

    public init(minimum: Duration = RecorderValues.commonStartMinimum, maximum: Duration = RecorderValues.commonStartMaximum) {
        self.minimum = minimum.nanoseconds
        self.maximum = maximum.nanoseconds
        if maximum == .zero { state.withLock { $0.start = 0 } }
    }

    /// A source to wait for, nil once the common start is decided.
    public func expect() -> Int? {
        state.withLock { state in
            guard state.start == nil else { return nil }
            defer { state.nextSource += 1 }
            state.expected.insert(state.nextSource)
            return state.nextSource
        }
    }

    /// A source that ended at `now` before it delivered is waited for no more; the common start is not before `now`, so
    /// the files the others held start together.
    public func withdraw(_ source: Int?, at now: Int64) {
        guard let source else { return }
        state.withLock { state in
            if state.expected.remove(source) != nil { state.latestDelivery = max(state.latestDelivery, now) }
        }
    }

    /// The common start, nil while it is not decided; `source` delivered at `now`, nil for a source not waited for.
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

    /// The nanoseconds from the common start to `now`, nil while it is not decided.
    public func sinceTheCommonStart(at now: Int64) -> Int64? { start(delivered: nil, at: now).map { now - $0 } }
}
