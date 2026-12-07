import Foundation
import Testing
@testable import RecorderLogic

@Suite struct TickGridTests {
    private let second: Int64 = 1_000_000_000

    @Test(arguments: [RecorderValues.framesPerSecond, 60])
    func ticksAreComputedFromTheStartNeverAccumulated(rate: Int) {
        let grid = TickGrid(framesPerSecond: rate)
        #expect(grid.time(ofTick: 0) == 0)
        #expect(grid.time(ofTick: Int64(rate)) == second)
        // Ten hours in, tick k is still exactly k / rate seconds.
        let tenHours = Int64(rate) * 36_000
        #expect(grid.time(ofTick: tenHours) == 36_000 * second)
        #expect(grid.seconds(ofTick: Int64(rate) * 3 / 2) == 1.5)
    }

    private func loop(rate: Int = RecorderValues.framesPerSecond, bound: Int? = nil) -> TickLoop<String> {
        TickLoop(grid: TickGrid(framesPerSecond: rate), lateTickBound: bound ?? 2 * rate)
    }

    @Test(arguments: [RecorderValues.framesPerSecond, 60])
    func theFirstTickAtOrAfterATimeAndTheLastAtOrBeforeIt(rate: Int) {
        let grid = TickGrid(framesPerSecond: rate)
        #expect(grid.firstTick(atOrAfter: -5) == 0)
        #expect(grid.firstTick(atOrAfter: 0) == 0)
        #expect(grid.firstTick(atOrAfter: 1) == 1)
        for tick in Int64(0)..<Int64(3 * rate) {
            let time = grid.time(ofTick: tick)
            #expect(grid.firstTick(atOrAfter: time) == tick)
            #expect(grid.firstTick(atOrAfter: time + 1) == tick + 1)
            #expect(grid.lastTick(atOrBefore: time) == tick)
            #expect(grid.lastTick(atOrBefore: grid.time(ofTick: tick + 1) - 1) == tick)
        }
        #expect(grid.lastTick(atOrBefore: -1) == nil)
    }

    /// The tick a frame "b" captured at `time` first shows on, after a frame "a" at t0.
    private func tickFirstShowing(at time: Int64, rate: Int) -> Int64? {
        var ticks = loop(rate: rate)
        var shown: Int64?
        ticks.receive("a", capturedAt: 0)
        ticks.receive("b", capturedAt: time)
        _ = ticks.advance(to: time + second) { tick, frame in
            if frame == "b", shown == nil { shown = tick }
            return true
        }
        return shown
    }

    /// A tick's middle is half a tick after its time; a frame first shows at the tick nearest its capture, up to half
    /// a tick before it.
    @Test(arguments: [RecorderValues.framesPerSecond, 60])
    func aFrameFirstAppearsAtTheTickNearestItsCapture(rate: Int) {
        let grid = TickGrid(framesPerSecond: rate)
        #expect(grid.middle(ofTick: 0) == second / Int64(2 * rate))
        #expect(grid.halfTick == second / Int64(2 * rate))
        #expect(grid.nearestTick(to: -5) == 0)
        for tick in Int64(1)..<Int64(3 * rate) {
            let time = grid.time(ofTick: tick)
            #expect(grid.middle(ofTick: tick) == (2 * tick + 1) * second / Int64(2 * rate))
            #expect(grid.nearestTick(to: grid.middle(ofTick: tick - 1) + 1) == tick)
            #expect(grid.nearestTick(to: grid.middle(ofTick: tick) - 1) == tick)
            #expect(tickFirstShowing(at: time - grid.halfTick + 2, rate: rate) == tick)
            #expect(tickFirstShowing(at: time + grid.halfTick - 2, rate: rate) == tick)
            #expect(tickFirstShowing(at: grid.middle(ofTick: tick) + 1, rate: rate) == tick + 1)
        }
    }

    /// A frame exactly at a tick's middle is as near the next tick: it shows at the earlier one.
    @Test(arguments: [RecorderValues.framesPerSecond, 60])
    func aFrameAtATicksMiddleShowsOnTheEarlierTick(rate: Int) {
        let grid = TickGrid(framesPerSecond: rate)
        for tick in Int64(1)..<Int64(3 * rate) {
            #expect(grid.nearestTick(to: grid.middle(ofTick: tick)) == tick)
            #expect(tickFirstShowing(at: grid.middle(ofTick: tick), rate: rate) == tick)
        }
    }

    private func middle(_ tick: Int64) -> Int64 { TickGrid.recording.middle(ofTick: tick) }

    @Test func eachTickWritesTheNewestFrameCapturedAtOrBeforeItsMiddle() {
        var ticks = loop()
        let grid = ticks.grid
        var written: [(Int64, String)] = []
        ticks.receive("a", capturedAt: grid.time(ofTick: 2) - 10)
        ticks.receive("b", capturedAt: middle(2) + 10)
        ticks.receive("c", capturedAt: grid.time(ofTick: 3))
        #expect(ticks.firstTick == 2)
        // Late in waking up: tick 2 still gets "a", never "b", captured after its middle.
        _ = ticks.advance(to: middle(4) + 5) { written.append(($0, $1)); return true }
        #expect(written.map(\.0) == [2, 3, 4])
        #expect(written.map(\.1) == ["a", "c", "c"])
        #expect(ticks.framesRepeatedForLateness == 0)
    }

    /// In a calibration run each written tick keeps the capture time of the frame it shows, so a frame's time can be
    /// read before the grid moved it to its tick; a repeated frame keeps its own capture time, a waiting tick too. The
    /// tick's middle chooses the frame, never moves its time.
    @Test func eachWrittenTickKeepsTheCaptureTimeOfItsFrame() {
        var ticks = TickLoop<String>(keepsFrameCaptureTimes: true)
        let grid = ticks.grid
        ticks.receive("a", capturedAt: grid.time(ofTick: 2) - 10)
        ticks.receive("b", capturedAt: grid.time(ofTick: 3) + 7)
        _ = ticks.advance(to: grid.time(ofTick: 3)) { _, _ in false }
        _ = ticks.advance(to: middle(4) + 5) { _, _ in true }
        #expect(ticks.frameCaptureTimes == [grid.time(ofTick: 2) - 10, grid.time(ofTick: 3) + 7, grid.time(ofTick: 3) + 7])
        var plain = loop()
        plain.receive("a", capturedAt: 0)
        _ = plain.advance(to: grid.time(ofTick: 1)) { _, _ in true }
        #expect(plain.frameCaptureTimes == nil, "only kept when asked: a recording's files would grow without bound")
    }

    @Test func aStillPictureOfAMinuteAndMoreRepeatsItsFrameOnEveryTick() {
        var ticks = loop()
        var written: [Int64] = []
        ticks.receive("still", capturedAt: 0)
        for step in 1...(75 * RecorderValues.framesPerSecond) {
            _ = ticks.advance(to: middle(Int64(step))) { tick, frame in
                #expect(frame == "still")
                written.append(tick)
                return true
            }
        }
        #expect(written == Array(0...Int64(75 * RecorderValues.framesPerSecond)))
    }

    @Test func aTickTheWriterCannotTakeIsWrittenLateWithItsOwnFrame() {
        var ticks = loop()
        var written: [(Int64, String)] = []
        ticks.receive("a", capturedAt: 0)
        #expect(ticks.advance(to: middle(1)) { _, _ in false } == .running)
        #expect(ticks.waitingTicks == 2)
        ticks.receive("b", capturedAt: middle(1) + 1)
        _ = ticks.advance(to: middle(2)) { written.append(($0, $1)); return true }
        #expect(written.map(\.0) == [0, 1, 2])
        // Ticks 0 and 1 waited, but carry the frame of their own middle.
        #expect(written.map(\.1) == ["a", "a", "b"])
        #expect(ticks.framesRepeatedForLateness == 2)
    }

    @Test(arguments: [RecorderValues.framesPerSecond, 60])
    func moreThanTheBoundOfWaitingTicksMeansTheWriterFellBehind(rate: Int) {
        var ticks = loop(rate: rate, bound: RecorderValues.videoFileLateTickSeconds * rate)
        ticks.receive("a", capturedAt: 0)
        let bound = Int64(RecorderValues.videoFileLateTickSeconds * rate)
        // Ticks 0 to bound - 1 wait: exactly the bound.
        #expect(ticks.advance(to: ticks.grid.middle(ofTick: bound - 1)) { _, _ in false } == .running)
        #expect(ticks.advance(to: ticks.grid.middle(ofTick: bound)) { _, _ in false } == .writerFellBehind)
    }

    /// The first tick is the one nearest the first frame, the earlier of two as near; never one before the capture's
    /// start, or the common start the ticker passes for it.
    @Test func theFirstTickIsTheNearestToTheFirstFrameNeverBeforeTheCapturesStart() {
        let grid = TickGrid.recording
        for (time, first) in [
            (grid.time(ofTick: 5) - grid.halfTick + 1, 5), (grid.time(ofTick: 5) + grid.halfTick - 1, 5),
            (middle(5), 5), (middle(5) + 1, 6),
        ] as [(Int64, Int64)] {
            var ticks = TickLoop<String>()
            ticks.receive("first", capturedAt: time)
            #expect(ticks.firstTick == first, "a first frame at \(time)")
        }
        var ticks = TickLoop<String>(notBefore: grid.time(ofTick: 10) + 1)
        // A frame stamped before the capture started, as a stream's first frame can be.
        ticks.receive("early", capturedAt: grid.time(ofTick: 3))
        #expect(ticks.firstTick == 11)
        var written: [Int64] = []
        _ = ticks.advance(to: middle(12)) { tick, _ in written.append(tick); return true }
        #expect(written == [11, 12])
        var atTheStart = TickLoop<String>(notBefore: grid.time(ofTick: 10))
        atTheStart.receive("nearest before the start", capturedAt: grid.time(ofTick: 10) - 1)
        #expect(atTheStart.firstTick == 10)
    }

    @Test func noTickIsWrittenBeforeTheFirstFrame() {
        var ticks = loop()
        var calls = 0
        #expect(ticks.advance(to: 10 * second) { _, _ in calls += 1; return true } == .running)
        #expect(calls == 0)
        #expect(ticks.lastWrittenTick == nil)
    }

    @Test func aFrameOlderThanTheNewestIsIgnored() {
        var ticks = loop()
        var written: [String] = []
        ticks.receive("new", capturedAt: 100)
        ticks.receive("old", capturedAt: 50)
        _ = ticks.advance(to: ticks.grid.time(ofTick: 1)) { written.append($1); return true }
        #expect(written == ["new"])
    }

    @Test func withoutADecisionDelayATickIsDecidedOnceItsMiddleHasPassed() {
        var ticks = loop()
        var written: [Int64] = []
        ticks.receive("a", capturedAt: 0)
        _ = ticks.advance(to: middle(1) - 1) { tick, _ in written.append(tick); return true }
        #expect(written == [0], "tick 1's time has passed, its middle not")
        _ = ticks.advance(to: middle(1)) { tick, _ in written.append(tick); return true }
        #expect(written == [0, 1])
    }

    /// A frame captured after a tick's time but before its middle belongs to that tick: arriving after the tick was
    /// decided, it is placed late and counted.
    @Test func aFrameStampedBeforeATicksMiddleArrivingAfterItsDecisionIsPlacedLate() {
        var ticks = loop()
        let grid = ticks.grid
        var written: [(Int64, String)] = []
        ticks.receive("a", capturedAt: 0)
        _ = ticks.advance(to: middle(1)) { written.append(($0, $1)); return true }
        ticks.receive("b", capturedAt: grid.time(ofTick: 1) + 1, arrivedAt: middle(1) + 5)
        _ = ticks.advance(to: middle(2)) { written.append(($0, $1)); return true }
        #expect(written.map(\.1) == ["a", "a", "b"])
        #expect(ticks.framesPlacedLate == 1)
        #expect(ticks.largestLateArrival == middle(1) + 5 - grid.time(ofTick: 1) - 1)
    }

    private let delay = RecorderValues.cameraDecisionDelay.nanoseconds

    @Test func aCameraFrameArrivingWithinTheDecisionDelayIsPlacedOnItsTick() {
        var ticks = TickLoop<String>(decisionDelay: delay)
        let grid = ticks.grid
        var written: [(Int64, String)] = []
        ticks.receive("a", capturedAt: 0)
        // Tick 1 waits: no frame captured after its middle has arrived and the delay has not passed.
        _ = ticks.advance(to: middle(1) + delay - 1) { written.append(($0, $1)); return true }
        #expect(written.map(\.0) == [0])
        ticks.receive("b", capturedAt: middle(1) - 1, arrivedAt: middle(1) + delay - 1)
        ticks.receive("c", capturedAt: middle(2) + 1, arrivedAt: middle(1) + delay - 1)
        // "c" was captured after tick 1's middle and tick 2's: both are decided, tick 3 still waits.
        _ = ticks.advance(to: grid.time(ofTick: 4)) { written.append(($0, $1)); return true }
        #expect(written.map(\.0) == [0, 1, 2])
        #expect(written.map(\.1) == ["a", "b", "b"])
        #expect(ticks.framesPlacedLate == 0)
    }

    @Test func aCameraTickWaitsTheDecisionDelayFromItsMiddle() {
        var ticks = TickLoop<String>(decisionDelay: delay)
        var written: [Int64] = []
        ticks.receive("a", capturedAt: 0)
        _ = ticks.advance(to: middle(2) + delay - 1) { tick, _ in written.append(tick); return true }
        #expect(written == [0, 1], "tick 2's time is 0.5 s old, its middle not")
        _ = ticks.advance(to: middle(2) + delay) { tick, _ in written.append(tick); return true }
        #expect(written == [0, 1, 2])
    }

    @Test func aCameraFrameArrivingAfterTheDecisionDelayIsPlacedLateAndCounted() {
        var ticks = TickLoop<String>(decisionDelay: delay)
        var written: [(Int64, String)] = []
        ticks.receive("a", capturedAt: 0)
        _ = ticks.advance(to: middle(1) + delay) { written.append(($0, $1)); return true }
        let late = middle(1) - 1
        ticks.receive("b", capturedAt: late, arrivedAt: late + delay + 300_000_000)
        _ = ticks.advance(to: middle(2) + delay) { written.append(($0, $1)); return true }
        #expect(written.map(\.1) == ["a", "a", "b"])
        #expect(ticks.framesPlacedLate == 1)
        #expect(ticks.largestLateArrival == delay + 300_000_000)
    }

    /// Of a burst of late frames only the one a tick shows is counted, once, however often it repeats.
    @Test func onlyALateFrameATickShowsIsCountedOnce() {
        var ticks = TickLoop<String>(decisionDelay: delay)
        let grid = ticks.grid
        var written: [String] = []
        ticks.receive("a", capturedAt: 0)
        _ = ticks.advance(to: middle(2) + delay) { written.append($1); return true }
        ticks.receive("b", capturedAt: grid.time(ofTick: 1), arrivedAt: middle(2) + delay)
        ticks.receive("c", capturedAt: grid.time(ofTick: 2), arrivedAt: middle(2) + delay + 1)
        _ = ticks.advance(to: middle(5) + delay) { written.append($1); return true }
        #expect(!written.contains("b"))
        #expect(written.filter { $0 == "c" }.count == 3)
        #expect(ticks.framesPlacedLate == 1)
        #expect(ticks.largestLateArrival == middle(2) + delay + 1 - grid.time(ofTick: 2))
    }

    /// At the file's end the ticks before it are decided with the frames there, though the last one's middle, and
    /// a camera's decision delay, have not passed.
    @Test func atTheFilesEndEveryTickBeforeTheEndIsDecidedWhateverItsMiddle() {
        var ticks = TickLoop<String>(decisionDelay: delay)
        let grid = ticks.grid
        var written: [(Int64, String)] = []
        ticks.receive("a", capturedAt: 0)
        ticks.receive("b", capturedAt: grid.time(ofTick: 3) + 1)
        ticks.end(before: grid.time(ofTick: 3) + 2)
        _ = ticks.advance(to: grid.time(ofTick: 3) + 2, waitingForLateFrames: false) { written.append(($0, $1)); return true }
        #expect(written.map(\.0) == [0, 1, 2, 3])
        #expect(written.map(\.1) == ["a", "a", "a", "b"])
    }

    @Test func aTickWaitingAtTheEndIsDroppedWhenItsTimeIsNotBeforeTheEnd() {
        var ticks = loop()
        var written: [Int64] = []
        ticks.receive("a", capturedAt: 0)
        _ = ticks.advance(to: middle(2)) { _, _ in false }
        ticks.end(before: ticks.grid.time(ofTick: 2))
        #expect(ticks.drain { tick, _ in written.append(tick); return true } == 0)
        #expect(written == [0, 1])
        #expect(ticks.lastWrittenTick == 1)
    }

    @Test func aTickAtTheEndItselfIsNotWritten() {
        var ticks = loop()
        var written: [Int64] = []
        ticks.receive("a", capturedAt: 0)
        ticks.end(before: ticks.grid.time(ofTick: 4))
        _ = ticks.advance(to: ticks.grid.time(ofTick: 9)) { tick, _ in written.append(tick); return true }
        #expect(written == [0, 1, 2, 3])
    }

    @Test func drainingWritesTheWaitingTicksInOrder() {
        var ticks = loop()
        ticks.receive("a", capturedAt: 0)
        _ = ticks.advance(to: middle(3)) { _, _ in false }
        var written: [Int64] = []
        #expect(ticks.drain { tick, _ in written.append(tick); return true } == 0)
        #expect(written == [0, 1, 2, 3])
        #expect(ticks.lastWrittenTick == 3)
        #expect(ticks.framesRepeatedForLateness == 4)
    }
}

@Suite struct SharedClockTests {
    @Test func aFramesHostTimeIsPlacedOnTheSharedClock() {
        let clock = SharedClock(reading: ClockReading(continuous: 5_000, host: 3_000))
        #expect(clock.sinceStart(continuous: 5_000) == 0)
        #expect(clock.sinceStart(continuous: 8_000) == 3_000)
        #expect(clock.sinceStart(host: 3_000) == 0)
        #expect(clock.sinceStart(host: 4_000) == 1_000)
    }

    @Test func afterASleepTheHostClockIsReadAgain() {
        var clock = SharedClock(reading: ClockReading(continuous: 5_000, host: 3_000))
        // A sleep of 60 s: the continuous clock went on, the host clock did not.
        let sleep: UInt64 = 60_000_000_000
        clock.reread(ClockReading(continuous: 10_000 + sleep, host: 8_000))
        #expect(clock.sinceStart(host: 8_000) == Int64(5_000 + sleep))
        #expect(clock.sinceStart(continuous: 10_000 + sleep) == Int64(5_000 + sleep))
    }
}

@Suite struct TimecodeTests {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!

    private func date(_ text: String) throws -> Date {
        try Date(text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted))
    }

    @Test func theExampleOfTheManifest() throws {
        // recorder.md: started 14:03:05.120, timecode 14:03:05:04.
        let timecode = Timecode(start: try date("2026-11-12T13:03:05.120Z"), timeZone: berlin)
        #expect(timecode.text(ofTick: 0) == "14:03:05:04")
        // 1476 s later, 14:27:41:04 (the screen file that came back).
        #expect(timecode.text(ofTick: 1476 * Int64(RecorderValues.framesPerSecond)) == "14:27:41:04")
    }

    @Test(arguments: [RecorderValues.framesPerSecond, 60])
    func framesCountAtTheGridsRate(rate: Int) throws {
        let timecode = Timecode(start: try date("2026-11-12T13:03:05.000Z"), timeZone: berlin, framesPerSecond: rate)
        #expect(timecode.text(ofTick: 0) == "14:03:05:00")
        #expect(timecode.text(ofTick: Int64(rate - 1)) == "14:03:05:\(rate - 1)")
        #expect(timecode.text(ofTick: Int64(rate)) == "14:03:06:00")
        #expect(timecode.frame(ofTick: 1) == timecode.frame(ofTick: 0) + 1)
    }

    /// 2026-10-25 in Berlin: 03:00 CEST becomes 02:00 CET, so the day has 25 hours.
    @Test func onTheDaylightSavingChangeTheTimecodeIsTheClockTime() throws {
        let timecode = Timecode(start: try date("2026-10-25T10:00:00.000Z"), timeZone: berlin)
        #expect(timecode.text(ofTick: 0) == "11:00:00:00")
        let spring = Timecode(start: try date("2026-03-29T10:00:00.000Z"), timeZone: berlin)
        #expect(spring.text(ofTick: 0) == "12:00:00:00")
    }

    @Test func midnightStartsOver() throws {
        let rate = RecorderValues.framesPerSecond
        let timecode = Timecode(start: try date("2026-11-12T22:59:59.000Z"), timeZone: berlin)
        #expect(timecode.text(ofTick: Int64(rate)) == "00:00:00:00")
        #expect(timecode.frame(ofTick: Int64(rate)) == 0)
    }
}
