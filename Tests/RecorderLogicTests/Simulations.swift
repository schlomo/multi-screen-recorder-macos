import Testing

/// The suites that simulate many recordings, each test computing for seconds of CPU: run one test at a time across all
/// of them, so they hold one thread of the cooperative pool (of 3 on CI's runner) and the tests bounded by real time
/// keep the others.
@Suite(.serialized) enum Simulations {}
