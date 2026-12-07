import Testing

/// The suites that simulate many recordings, whose tests compute for up to tens of seconds without suspending: run one
/// test at a time across all of them, so they hold one thread of the cooperative pool (of 3 on CI's runner) and the
/// real-time-bounded tests keep the others.
@Suite(.serialized) enum Simulations {}
