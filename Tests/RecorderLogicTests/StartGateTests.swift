import Testing
@testable import RecorderLogic

@Suite struct StartGateTests {
    private let second: Int64 = 1_000_000_000

    @Test func theCommonStartWaitsForEverySourceAndTheMinimum() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        let camera = gate.expect()
        #expect(gate.start(delivered: screen, at: 1 * second) == nil)
        #expect(gate.start(delivered: camera, at: 2 * second) == nil)
        #expect(gate.start(delivered: screen, at: 3 * second) == 3 * second)
    }

    /// `msr record --duration` counts from the common start (D94), so a recording has its full duration of files.
    @Test func theTimeSinceTheCommonStartIsCountedOnceItIsDecided() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        #expect(gate.sinceTheCommonStart(at: 2 * second) == nil)
        #expect(gate.start(delivered: screen, at: 4 * second) == 4 * second)
        #expect(gate.sinceTheCommonStart(at: 7 * second) == 3 * second)
    }

    @Test func theCommonStartIsTheLastSourcesFirstDeliveryAfterTheMinimum() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        let camera = gate.expect()
        #expect(gate.start(delivered: screen, at: 1 * second) == nil)
        #expect(gate.start(delivered: screen, at: 4 * second) == nil)
        #expect(gate.start(delivered: camera, at: 5 * second) == 5 * second)
        #expect(gate.start(delivered: nil, at: 9 * second) == 5 * second)
    }

    @Test func aSourceThatNeverDeliversHoldsTheCommonStartOnlyUntilTheMaximum() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        _ = gate.expect()
        #expect(gate.start(delivered: screen, at: 9 * second) == nil)
        #expect(gate.start(delivered: screen, at: 10 * second) == 10 * second)
    }

    @Test func aSourceExpectedOnceTheCommonStartIsDecidedIsNotWaitedFor() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        #expect(gate.start(delivered: gate.expect(), at: 3 * second) == 3 * second)
        #expect(gate.expect() == nil)
    }

    @Test func aWithdrawnSourceIsNotWaitedFor() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        let replacedCamera = gate.expect()
        #expect(gate.start(delivered: screen, at: 1 * second) == nil)
        gate.withdraw(replacedCamera, at: 2 * second)
        #expect(gate.start(delivered: nil, at: 3 * second) == 3 * second)
    }

    /// A source withdrawn after the minimum decides the common start then, not in the past: what the others held
    /// until then reaches back only so far.
    @Test func aSourceWithdrawnAfterTheMinimumStartsTheFilesThen() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        let failingCamera = gate.expect()
        #expect(gate.start(delivered: screen, at: 1 * second) == nil)
        #expect(gate.start(delivered: nil, at: 5 * second) == nil)
        gate.withdraw(failingCamera, at: 6 * second)
        #expect(gate.start(delivered: nil, at: 6 * second) == 6 * second)
    }

    @Test func anOpenGatesCommonStartIsT0() {
        #expect(StartGate.open.start(delivered: StartGate.open.expect(), at: 0) == 0)
    }
}
