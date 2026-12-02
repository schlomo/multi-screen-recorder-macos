import Testing
@testable import RecorderLogic

@Suite struct StartGateTests {
    private let second: Int64 = 1_000_000_000

    @Test func theStartWaitsForEverySourceAndTheMinimum() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        let camera = gate.expect()
        #expect(gate.start(delivered: screen, at: 1 * second) == nil)
        #expect(gate.start(delivered: camera, at: 2 * second) == nil)
        #expect(gate.start(delivered: screen, at: 3 * second) == 3 * second)
    }

    @Test func theStartIsTheLastSourcesFirstDeliveryAfterTheMinimum() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        let camera = gate.expect()
        #expect(gate.start(delivered: screen, at: 1 * second) == nil)
        #expect(gate.start(delivered: screen, at: 4 * second) == nil)
        #expect(gate.start(delivered: camera, at: 5 * second) == 5 * second)
        #expect(gate.start(delivered: nil, at: 9 * second) == 5 * second)
    }

    @Test func aSourceThatNeverDeliversHoldsTheStartOnlyUntilTheMaximum() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        _ = gate.expect()
        #expect(gate.start(delivered: screen, at: 9 * second) == nil)
        #expect(gate.start(delivered: screen, at: 10 * second) == 10 * second)
    }

    @Test func aSourceExpectedOnceTheStartIsDecidedIsNotWaitedFor() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        #expect(gate.start(delivered: gate.expect(), at: 3 * second) == 3 * second)
        #expect(gate.expect() == nil)
    }

    @Test func aWithdrawnSourceIsNotWaitedFor() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let screen = gate.expect()
        let replacedCamera = gate.expect()
        #expect(gate.start(delivered: screen, at: 1 * second) == nil)
        gate.withdraw(replacedCamera)
        #expect(gate.start(delivered: nil, at: 3 * second) == 3 * second)
    }

    @Test func anOpenGateStartsAtOnce() {
        #expect(StartGate.open.start(delivered: StartGate.open.expect(), at: 0) == 0)
    }
}
