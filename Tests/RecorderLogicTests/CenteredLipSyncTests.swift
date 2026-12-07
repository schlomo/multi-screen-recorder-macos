import Testing
@testable import RecorderLogic

extension Simulations {
    /// A camera calibrated and then recorded, both through the tick loop, its frames exposed sharply: the first frame
    /// showing a flash lands on its sound (the flash's time, as an audio file places its samples exactly) on average,
    /// each within half its frame interval and half a tick.
    @Suite struct CenteredLipSyncTests {
        private let grid = TickGrid.recording
        private let second = 1_000_000_000.0
        /// How long each flash lights the picture.
        private let lit = 0.2
        /// Flashes spread evenly over a frame interval at 101 phases, an odd count, so their median halfway delay is
        /// exactly the middle phase's.
        private let flashCount = 101

        /// The camera frame each written tick shows, by its index into `stamps`, with the tick.
        private func ticks(showing stamps: [Double], until end: Double) -> [(tick: Int64, frame: Int)] {
            var loop = TickLoop<Int>()
            var written: [(tick: Int64, frame: Int)] = []
            for (index, stamp) in stamps.enumerated() {
                let time = Int64((stamp * second).rounded())
                loop.receive(index, capturedAt: time)
                _ = loop.advance(to: time) { written.append(($0, $1)); return true }
            }
            _ = loop.advance(to: Int64(end * second)) { written.append(($0, $1)); return true }
            return written
        }

        /// Whether each exposure, in order, is within a flash's light.
        private func isLit(_ exposures: [Double], by flashes: [Double]) -> [Bool] {
            var next = 0
            return exposures.map { exposure in
                while next < flashes.count, flashes[next] + lit <= exposure { next += 1 }
                return next < flashes.count && exposure >= flashes[next]
            }
        }

        /// `count` flashes, `2 * apart` seconds apart after `phase`, the n-th moved on by (n + 0.5) / `count` of
        /// `interval`, so together they fall at every phase of a frame.
        private func flashTimes(count: Int, apart: Double, phase: Double, across interval: Double) -> [Double] {
            (0..<count).map { (index: Int) -> Double in
                let start: Double = phase + Double(1 + 2 * index) * apart
                let step: Double = (Double(index) + 0.5) / Double(count) * interval
                return start + step
            }
        }

        /// The saved picture delay of a camera whose picture comes `delay` after the light, calibrated against flashes
        /// at every phase of its frames as the file shows them.
        private func calibratedDelay(delay: Double, format: CameraFormat, interval: Double, phase: Double) -> Double? {
            let shownInterval = max(interval, 1 / Double(grid.framesPerSecond))
            let flashes = flashTimes(count: flashCount, apart: 0.8, phase: phase, across: shownInterval)
            let exposures = (0..<Int((flashes.last! + 2) / interval)).map { phase + Double($0) * interval }
            let written = ticks(showing: exposures.map { $0 + delay }, until: flashes.last! + 2)
            let times = written.map { exposures[$0.frame] + delay }
            let lit = isLit(exposures, by: flashes)
            let lumas = written.map { lit[$0.frame] ? 1.0 : 0.0 }
            let found = CalibrationAnalysis.flashes(times: times, lumas: lumas, aimed: flashes, needed: 0.5)
            let delays = zip(found, flashes).map { $0 - $1 }.sorted()
            guard found.count == flashCount else { return nil }
            return CalibrationAnalysis.pictureDelay(
                halfwayDelay: delays[delays.count / 2], frameInterval: CalibrationAnalysis.cameraFrameInterval(times: times, format: format))
        }

        /// Where each flash first shows, its tick's time less the flash's, in seconds, in a recording stamping the
        /// frames earlier by the saved picture delay.
        private func landings(delay: Double, saved: Double, interval: Double, phase: Double) -> [Double] {
            let steps = 37
            let flashes = flashTimes(count: steps, apart: 0.9, phase: phase, across: interval)
            let exposures = (0..<Int((flashes.last! + 2) / interval)).map { phase + Double($0) * interval }
            let written = ticks(showing: exposures.map { $0 + delay - saved }, until: flashes.last! + 2)
            return flashes.map { flash in
                guard let first = written.first(where: { exposures[$0.frame] >= flash }) else { return .infinity }
                return grid.seconds(ofTick: first.tick) - flash
            }
        }

        @Test(arguments: [30.0, 25, 60, 15, 50])
        func aCalibratedCamerasFlashLandsOnItsSoundOnAverage(framesPerSecond: Double) {
            let format = CameraFormat(size: FrameSize(width: 1280, height: 720), maxFramesPerSecond: framesPerSecond)
            let interval = 1 / framesPerSecond
            let tick = 1 / Double(grid.framesPerSecond)
            var all: [Double] = []
            // Phases of the camera's frames against the ticks, evenly over a frame interval or a tick, the longer.
            func phases(_ count: Int) -> [Double] { (0..<count).map { (Double($0) + 0.5) / Double(count) * max(interval, tick) } }
            for delay in [0.047, 0.163, 0.291] {
                for calibrated in phases(4) {
                    let saved = calibratedDelay(delay: delay, format: format, interval: interval, phase: calibrated)
                    #expect(saved != nil, "every flash found at \(framesPerSecond) fps")
                    guard let saved else { continue }
                    for recorded in phases(24) { all += landings(delay: delay, saved: saved, interval: interval, phase: recorded) }
                }
            }
            let mean = all.reduce(0, +) / Double(all.count)
            #expect(abs(mean) <= 0.001, "mean \(mean * 1000) ms at \(framesPerSecond) fps")
            // A camera faster than the ticks at a rate not a multiple of theirs, its file keeping its frames one or two
            // apart, lands within a tick either way.
            let irregular = interval < tick && framesPerSecond.truncatingRemainder(dividingBy: Double(grid.framesPerSecond)) != 0
            let bound = (irregular ? 2 * tick : interval + tick) / 2 + 0.001
            #expect(all.allSatisfy { abs($0) <= bound }, "from \(all.min()! * 1000) to \(all.max()! * 1000) ms, bound \(bound * 1000) ms")
            if framesPerSecond == 30 {
                let withinHalf = Double(all.filter { abs($0) <= interval / 2 + 0.001 }.count) / Double(all.count)
                #expect(withinHalf >= 0.7, "about 3 in 4 within half a frame: \(withinHalf)")
            }
        }
    }
}
