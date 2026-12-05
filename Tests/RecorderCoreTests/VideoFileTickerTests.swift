import CoreVideo
import Foundation
import RecorderLogic
import Testing
@testable import RecorderCore

/// A screen file's ticks with a stand-in writer: what reaches the
/// recording manifest when a writer fails, falls behind or is slow at the end.
@Suite struct VideoFileTickerTests {
    final class StandInWriter: VideoFileWriting, @unchecked Sendable {
        let firstTick: Int64
        var isReady = true
        var isGuideReady = true
        /// Refuses the next `refusals` video appends, then takes every one:
        /// ready on an event, never after a time, so a slow machine changes
        /// nothing. `videoRefusals` counts the refusals, so a test sees how
        /// often its drain asked.
        func becomesReady(afterRefusals refusals: Int) {
            videoRefusalsLeft = refusals
            videoRefusals = 0
        }
        /// The same for the guide samples, counted in `guideRefusals`.
        func becomesGuideReady(afterRefusals refusals: Int) {
            guideRefusalsLeft = refusals
            guideRefusals = 0
        }
        private var videoRefusalsLeft: Int?
        private var guideRefusalsLeft: Int?
        private(set) var videoRefusals = 0
        private(set) var guideRefusals = 0

        private var takesVideo: Bool {
            if isReady { return true }
            if videoRefusalsLeft == 0 {
                isReady = true
                return true
            }
            videoRefusals += 1
            videoRefusalsLeft = videoRefusalsLeft.map { $0 - 1 }
            return false
        }

        private var takesGuide: Bool {
            if isReady, isGuideReady { return true }
            if isReady, guideRefusalsLeft == 0 {
                isGuideReady = true
                return true
            }
            guideRefusals += 1
            guideRefusalsLeft = guideRefusalsLeft.map { $0 - 1 }
            return false
        }

        var appendError: VideoFileWriterError?
        var finishError: VideoFileWriterError?
        private(set) var written: [Int64] = []
        private(set) var finishedAt: Int64??

        private(set) var guides: [(GuideTrack, Int64, Int)] = []
        /// The first channel of every guide sample written, in order.
        private(set) var guideSamples: [GuideTrack: [Float]] = [:]

        init(firstTick: Int64) { self.firstTick = firstTick }

        func appendGuide(_ guide: GuideTrack, _ channels: [[Float]], at position: Int64) throws(VideoFileWriterError) -> Bool {
            if let appendError { throw appendError }
            guard takesGuide else { return false }
            guides.append((guide, position, channels[0].count))
            guideSamples[guide, default: []] += channels[0]
            return true
        }

        func append(_ frame: CVPixelBuffer, tick: Int64) throws(VideoFileWriterError) -> Bool {
            if let appendError { throw appendError }
            guard takesVideo else { return false }
            written.append(tick)
            return true
        }

        func finish(lastTick: Int64?) async throws(VideoFileWriterError) {
            finishedAt = .some(lastTick)
            if let finishError { throw finishError }
        }
    }

    private let grid = TickGrid.recording
    private let frame: CVPixelBuffer = {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 16, 16, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, nil, &buffer)
        return buffer!
    }()

    /// A ticker whose writer is kept for inspection.
    private func ticker(
        captureStart: Int64 = 0, drainTimeout: Duration = .milliseconds(50), startGate: StartGate = .open, keepsFrameCaptureTimes: Bool = false
    ) -> (VideoFileTicker<RecordingManifest.ScreenFile>, () -> StandInWriter?) {
        nonisolated(unsafe) var made: StandInWriter?
        let ticker = VideoFileTicker<RecordingManifest.ScreenFile>(
            captureStart: captureStart, drainTimeout: drainTimeout, startGate: startGate, keepsFrameCaptureTimes: keepsFrameCaptureTimes) { firstTick throws(VideoFileWriterError) in
            let writer = StandInWriter(firstTick: firstTick)
            made = writer
            return (writer, RecordingManifest.ScreenFile(
                name: "f.mov", screen: "D", screenUUID: "U", frameSize: FrameSize(width: 16, height: 16),
                start: TickGrid.recording.seconds(ofTick: firstTick), timecode: "00:00:00:00"))
        }
        return (ticker, { made })
    }

    /// A screen whose picture does not change sends one frame: its file starts at the common start by the feed's timer,
    /// not at a next frame that never comes (D94).
    @Test func aStillScreensFileStartsAtTheCommonStart() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let (ticker, writer) = ticker(startGate: gate)
        #expect(ticker.receive(frame, capturedAt: grid.time(ofTick: 15), arrivedAt: grid.time(ofTick: 15)) == .none)
        #expect(ticker.waitsForTheCommonStart)
        #expect(ticker.startIfDue(now: grid.time(ofTick: 89)) == .none)
        guard case .fileStarted = ticker.startIfDue(now: grid.time(ofTick: 90)) else { Issue.record("no file"); return }
        #expect(writer()?.firstTick == 90)
        #expect(!ticker.waitsForTheCommonStart)
        #expect(ticker.tick(now: grid.time(ofTick: 92)) == nil)
        #expect(writer()?.written == [90, 91, 92])
    }

    /// A frame that arrived before the common start was there before it, though its display time can be later (the VM
    /// stamped them 0.3 to 4.2 ms after their arrival): the file still starts at the common start, not a tick later.
    @Test func aFrameHeldFromBeforeTheCommonStartStartsTheFileThereWhateverItsDisplayTime() {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let (ticker, writer) = ticker(startGate: gate)
        let arrival = grid.time(ofTick: 90) - 3_000_000
        #expect(ticker.receive(frame, capturedAt: grid.time(ofTick: 90) + 10_000_000, arrivedAt: arrival) == .none)
        guard case .fileStarted = ticker.startIfDue(now: grid.time(ofTick: 90)) else { Issue.record("no file"); return }
        #expect(writer()?.firstTick == 90)
        #expect(ticker.tick(now: grid.time(ofTick: 91)) == nil)
        #expect(writer()?.written == [90, 91])
    }

    /// A ticker that ends before its first frame is not waited for by the common start (D94).
    @Test func aTickerEndingWithoutAFrameIsNotWaitedFor() async {
        let gate = StartGate(minimum: .seconds(3), maximum: .seconds(10))
        let other = gate.expect()
        let (ticker, _) = ticker(startGate: gate)
        #expect(await ticker.finish(now: grid.time(ofTick: 30), writeWaitingTicks: true) == nil)
        #expect(gate.start(delivered: other, at: grid.time(ofTick: 90)) == grid.time(ofTick: 90))
    }

    @Test func theFileEndCarriesItsStartEntryAndItsFinalState() async throws {
        let (ticker, writer) = ticker()
        guard case .fileStarted(let entry) = ticker.receive(frame, capturedAt: 0, arrivedAt: 0) else { Issue.record("no file"); return }
        #expect(entry.name == "f.mov")
        #expect(ticker.tick(now: grid.time(ofTick: 2)) == nil)
        let end = try #require(await ticker.finish(now: grid.time(ofTick: 2), writeWaitingTicks: true))
        #expect(end.file.name == "f.mov")
        #expect(end.file.state == .finalized)
        #expect(end.file.end == grid.seconds(ofTick: 3))
        #expect(end.error == nil)
        #expect(writer()?.written == [0, 1, 2])
    }

    /// A calibration run's file entry keeps each written frame's capture time in seconds; a recording's keeps none.
    @Test func theFileEndCarriesItsFramesCaptureTimesOnlyWhenAsked() async throws {
        for keeps in [true, false] {
            let (ticker, _) = ticker(keepsFrameCaptureTimes: keeps)
            _ = ticker.receive(frame, capturedAt: 5_000_000, arrivedAt: 5_000_000)
            _ = ticker.receive(frame, capturedAt: grid.time(ofTick: 2) - 1_000_000, arrivedAt: grid.time(ofTick: 2) - 1_000_000)
            #expect(ticker.tick(now: grid.time(ofTick: 2)) == nil)
            let end = try #require(await ticker.finish(now: grid.time(ofTick: 2), writeWaitingTicks: true))
            // The file starts at tick 1, the first at or after the first frame.
            let seconds = [0.005, grid.seconds(ofTick: 2) - 0.001]
            #expect(end.file.frameCaptureTimes.map { $0.count == 2 && zip($0, seconds).allSatisfy { abs($0 - $1) < 1e-9 } } == (keeps ? true : nil))
        }
    }

    /// Guide samples are placed in the file from its first tick; those
    /// before it are dropped, and those the writer cannot take wait.
    @Test func guideSamplesArePlacedFromTheFilesFirstTick() throws {
        let (ticker, writer) = ticker()
        // Before a file: nothing.
        #expect(ticker.receiveGuide(.audioInputs, [[0, 0]], positionFromStart: 0) == nil)
        _ = ticker.receive(frame, capturedAt: grid.time(ofTick: 2) - 1, arrivedAt: grid.time(ofTick: 2))
        let made = try #require(writer())
        #expect(made.firstTick == 2)
        let samplesPerTick = RecorderValues.audioSampleRate / RecorderValues.framesPerSecond
        let chunk = [Float](repeating: 0, count: 4800)
        _ = ticker.receiveGuide(.audioInputs, [chunk], positionFromStart: 0)
        made.isReady = false
        _ = ticker.receiveGuide(.systemAudio, [chunk, chunk], positionFromStart: 4800)
        made.isReady = true
        #expect(ticker.tick(now: grid.time(ofTick: 2)) == nil)
        #expect(made.guides.map(\.0) == [.audioInputs, .systemAudio])
        #expect(made.guides.map(\.1) == [0, Int64(4800 - 2 * samplesPerTick)])
        #expect(made.guides.map(\.2) == [4800 - 2 * samplesPerTick, 4800])
    }

    /// A ticker's file from tick 0, its microphones' source delivering
    /// 0.25 from t0 on, handed over up to `handedOver` samples.
    private func guidedFile(
        handedOver: Int, guideReady: Bool = true, drainTimeout: Duration = .milliseconds(50)
    ) throws -> (VideoFileTicker<RecordingManifest.ScreenFile>, StandInWriter, GuideTrackMix) {
        let (ticker, writer) = ticker(drainTimeout: drainTimeout)
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        let made = try #require(writer())
        made.isGuideReady = guideReady
        var mix = GuideTrackMix(.audioInputs)
        mix.add(source: "A", channelCount: 1)
        mix.receive([[Float](repeating: 0.25, count: handedOver)], from: "A", at: 0)
        _ = ticker.receiveGuide(.audioInputs, mix.mix(upTo: Int64(handedOver)), positionFromStart: 0)
        return (ticker, made, mix)
    }

    private let videoSamples = 31 * RecorderValues.audioSampleRate / RecorderValues.framesPerSecond

    /// The last mix as the capture gives it: what the feed handed over
    /// since `handedOver`, mixed in 100 ms steps, then a peek up to the
    /// video's end.
    private func lastMix(_ mix: inout GuideTrackMix, from handedOver: Int64, handOverUpTo end: Int64, videoEnd: Int64) -> GuideLastMix {
        var pending: [GuideLastMix.Chunk] = []
        var position = handedOver
        while position < end {
            let next = min(end, position + 4800)
            pending.append(.init(guide: .audioInputs, channels: mix.mix(upTo: next), positionFromStart: position))
            position = next
        }
        let peek = mix.peek(upTo: videoEnd)
        return GuideLastMix(pending: pending, peeks: [.audioInputs: .init(start: peek.start, channels: peek.channels)])
    }

    /// At the end, the hand-overs that came while the file ended and a peek
    /// at what the sources delivered: the guide tracks end exactly with the
    /// video, with sound, not padding, however long the end took, also when
    /// the video's last ticks waited for the writer and the feed handed over
    /// past the video's end.
    @Test func theGuideTracksEndWithTheVideoAfterAStreamStopLongerThanFiveSeconds() async throws {
        let ticksOfVideo: Int64 = 7 * 30
        let videoSamples = Int((ticksOfVideo + 1) * 1600)
        let handedOver = 48_000
        let (ticker, made, handed) = try guidedFile(handedOver: handedOver, drainTimeout: .seconds(120))
        var mix = handed
        mix.receive([[Float](repeating: 0.25, count: videoSamples - handedOver + 9600)], from: "A", at: 1_000_000_000)
        #expect(ticker.tick(now: grid.time(ofTick: ticksOfVideo - 3)) == nil)
        // The video's last ticks wait for the writer.
        made.isReady = false
        made.becomesReady(afterRefusals: 4)
        // The stream took 6 s to stop; the feed went on handing over, past the video's end.
        let last = lastMix(&mix, from: Int64(handedOver), handOverUpTo: Int64(videoSamples + 4800), videoEnd: Int64(videoSamples))
        let end = try #require(await ticker.finish(now: grid.time(ofTick: ticksOfVideo), writeWaitingTicks: true) { videoEnd in
            #expect(videoEnd == Int64(videoSamples))
            return last
        })
        #expect(made.videoRefusals == 4)
        #expect(made.written.last == ticksOfVideo)
        let samples = try #require(made.guideSamples[.audioInputs])
        #expect(samples.count == videoSamples)
        #expect(samples.allSatisfy { $0 == 0.25 })
        #expect(end.guideTracksCut.isEmpty)
    }

    /// A long last mix waits for the writer as one, so the bound on waiting
    /// hand-overs drops none of it.
    @Test func aLongLastMixIsNotDroppedWhileTheWriterWaits() async throws {
        let ticksOfVideo: Int64 = 7 * 30
        let videoSamples = Int((ticksOfVideo + 1) * 1600)
        let handedOver = 48_000
        let (ticker, made, handed) = try guidedFile(handedOver: handedOver, drainTimeout: .seconds(120))
        var mix = handed
        mix.receive([[Float](repeating: 0.25, count: videoSamples - handedOver)], from: "A", at: 1_000_000_000)
        #expect(ticker.tick(now: grid.time(ofTick: ticksOfVideo)) == nil)
        let last = lastMix(&mix, from: Int64(handedOver), handOverUpTo: Int64(videoSamples - 9600), videoEnd: Int64(videoSamples))
        #expect(last.pending.count > 20)
        made.isGuideReady = false
        made.becomesGuideReady(afterRefusals: 4)
        let end = try #require(await ticker.finish(now: grid.time(ofTick: ticksOfVideo), writeWaitingTicks: true) { _ in last })
        #expect(made.guideRefusals == 4)
        let samples = try #require(made.guideSamples[.audioInputs])
        #expect(samples.count == videoSamples)
        #expect(samples.allSatisfy { $0 == 0.25 })
        #expect(end.guideTracksCut.isEmpty)
    }

    /// A last mix the writer does not take within the drain timeout is told.
    @Test func aLastMixTheWriterDoesNotTakeInTimeIsTold() async throws {
        let (ticker, made, mix) = try guidedFile(handedOver: 48_000)
        #expect(ticker.tick(now: grid.time(ofTick: 30)) == nil)
        made.isGuideReady = false
        let peek = mix.peek(upTo: Int64(videoSamples))
        let end = try #require(await ticker.finish(now: grid.time(ofTick: 30), writeWaitingTicks: true) { _ in
            GuideLastMix(pending: [], peeks: [.audioInputs: .init(start: peek.start, channels: peek.channels)])
        })
        #expect(made.guideSamples[.audioInputs]?.count == 48_000)
        #expect(end.guideTracksCut == [GuideTrackCut(guide: .audioInputs, why: .writerTimedOut)])
        #expect(end.file.state == .finalized)
    }

    /// Should the feed have mixed past what the file received, the tail is
    /// not padded: nothing is written and the file end says so.
    @Test func aLastMixThatStartsAfterWhatTheFileReceivedWritesNothingAndSaysSo() async throws {
        let (ticker, made, handed) = try guidedFile(handedOver: 48_000)
        var mix = handed
        _ = mix.mix(upTo: 52_800)
        #expect(ticker.tick(now: grid.time(ofTick: 30)) == nil)
        let peek = mix.peek(upTo: 49_600)
        let end = try #require(await ticker.finish(now: grid.time(ofTick: 30), writeWaitingTicks: true) { _ in
            GuideLastMix(pending: [], peeks: [.audioInputs: .init(start: peek.start, channels: peek.channels)])
        })
        #expect(made.guideSamples[.audioInputs]?.count == 48_000)
        #expect(end.guideTracksCut == [GuideTrackCut(guide: .audioInputs, why: .samplesGone)])
    }

    /// The guide samples at the end wait for the writer as the ticks do.
    @Test func theLastGuideSamplesWaitForTheWriterWithinTheDrainTimeout() async throws {
        // A drain timeout far above the writer's wait, so a slow machine passes too.
        let (ticker, made, mix) = try guidedFile(handedOver: videoSamples, guideReady: false, drainTimeout: .seconds(120))
        #expect(ticker.tick(now: grid.time(ofTick: 30)) == nil)
        #expect(made.guides.isEmpty)
        made.becomesGuideReady(afterRefusals: 4)
        let peek = mix.peek(upTo: Int64(videoSamples))
        _ = try #require(await ticker.finish(now: grid.time(ofTick: 30), writeWaitingTicks: true) { _ in
            GuideLastMix(pending: [], peeks: [.audioInputs: .init(start: peek.start, channels: peek.channels)])
        })
        #expect(made.guideRefusals == 4)
        #expect(made.guides.map(\.2).reduce(0, +) == videoSamples, "\(made.guides.map(\.2))")
    }

    @Test func aWriterErrorReachesTheFileEnd() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        writer()?.appendError = VideoFileWriterError(description: "cannot write f.mov: no luck", isDiskFull: false)
        #expect(ticker.tick(now: grid.time(ofTick: 1)) == .writerFailed("cannot write f.mov: no luck"))
        writer()?.finishError = VideoFileWriterError(description: "cannot finalize f.mov: no luck", isDiskFull: false)
        let end = try #require(await ticker.finish(now: grid.time(ofTick: 1), writeWaitingTicks: false))
        #expect(end.file.state == .notFinalized)
        #expect(end.error == VideoFileWriterError(description: "cannot write f.mov: no luck", isDiskFull: false))
    }

    /// A failed writer's status is final: its file ends at once, at the tick after the last one it took, with no
    /// wait for waiting ticks, guide samples or the last mix, though the end asks to write them (D88).
    @Test func aFailedWritersFileEndsAtOnceAfterItsLastTick() async throws {
        let (ticker, writer) = ticker(drainTimeout: .seconds(120))
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        #expect(ticker.tick(now: grid.time(ofTick: 9)) == nil)
        let made = try #require(writer())
        made.isGuideReady = false
        _ = ticker.receiveGuide(.audioInputs, [[Float](repeating: 0.25, count: 4800)], positionFromStart: 0)
        made.appendError = VideoFileWriterError(description: "cannot write f.mov: -11800", isDiskFull: false)
        #expect(ticker.tick(now: grid.time(ofTick: 12)) == .writerFailed("cannot write f.mov: -11800"))
        let clock = ContinuousClock()
        let started = clock.now
        nonisolated(unsafe) var askedForTheLastMix = false
        let end = try #require(await ticker.finish(now: grid.time(ofTick: 12), writeWaitingTicks: true) { _ in
            askedForTheLastMix = true
            return GuideLastMix(pending: [], peeks: [:])
        })
        #expect(clock.now - started < .seconds(60))
        #expect(!askedForTheLastMix)
        #expect(made.written == Array(0...9))
        #expect(end.file.end == grid.seconds(ofTick: 10))
        #expect(end.error == VideoFileWriterError(description: "cannot write f.mov: -11800", isDiskFull: false))
    }

    @Test func aFullDiskEndsAsDiskFull() {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        writer()?.appendError = VideoFileWriterError(description: "full", isDiskFull: true)
        #expect(ticker.tick(now: grid.time(ofTick: 1)) == .diskFull)
    }

    @Test func aFullDiskReachesTheFileEndAsAFullDisk() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        writer()?.appendError = VideoFileWriterError(description: "full", isDiskFull: true)
        _ = ticker.tick(now: grid.time(ofTick: 1))
        let end = try #require(await ticker.finish(now: grid.time(ofTick: 1), writeWaitingTicks: false))
        #expect(end.error?.isDiskFull == true)
    }

    @Test func aWriterThatFellBehindIsStillFinalized() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        writer()?.isReady = false
        let behind = Int64(RecorderValues.lateTickBound) + 1
        #expect(ticker.tick(now: grid.time(ofTick: behind)) == .writerFellBehind)
        let end = try #require(await ticker.finish(now: grid.time(ofTick: behind), writeWaitingTicks: false))
        #expect(writer()?.finishedAt != nil)
        #expect(end.file.state == .finalized)
    }

    @Test func aDrainThatTimesOutStillFinalizesAndSaysSo() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        writer()?.isReady = false
        _ = ticker.tick(now: grid.time(ofTick: 3))
        let end = try #require(await ticker.finish(now: grid.time(ofTick: 3), writeWaitingTicks: true))
        #expect(writer()?.finishedAt != nil)
        #expect(end.file.state == .finalized)
        #expect(end.error?.description.contains("4 ticks") == true)
    }

    @Test func theTicksDueAtTheEndAreWrittenBeforeTheFileIsFinalized() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        _ = ticker.tick(now: grid.time(ofTick: 1))
        let end = try #require(await ticker.finish(now: grid.time(ofTick: 4), writeWaitingTicks: true))
        #expect(writer()?.written == [0, 1, 2, 3, 4])
        #expect(end.file.end == grid.seconds(ofTick: 5))
    }

    /// The recording stops at 37.896 s; its stop moment is told at once, the feeds finish later, and the timer of a
    /// feed has run on: every video file ends at the tick boundary at or after the stop moment, in 30 fps ticks.
    private let stopMoment = Int64(37_896_000_000)
    private var lastTickBeforeTheStop: Int64 { grid.lastTick(atOrBefore: stopMoment - 1)! }

    @Test func aMovingScreensFileEndsAtTheFirstTickBoundaryAtOrAfterTheStopMoment() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        ticker.ending(at: stopMoment)
        _ = ticker.receive(frame, capturedAt: stopMoment - 5_000_000, arrivedAt: stopMoment - 5_000_000)
        _ = ticker.tick(now: grid.time(ofTick: lastTickBeforeTheStop + 2))
        let end = try #require(await ticker.finish(now: grid.time(ofTick: lastTickBeforeTheStop + 2), writeWaitingTicks: true))
        #expect(writer()?.written.last == lastTickBeforeTheStop)
        #expect(grid.time(ofTick: lastTickBeforeTheStop + 1) >= stopMoment)
        #expect(end.file.end == grid.seconds(ofTick: lastTickBeforeTheStop + 1))
    }

    /// A feed's timer can fire between the stop moment and the moment the ticker is told of it: that tick must not
    /// lengthen the file (the probe: stop at 37.896 s, timer at 37.905 s; the file ends at 37.900 s).
    @Test func aTickWrittenBetweenTheStopMomentAndBeingToldOfItDoesNotLengthenTheFile() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        _ = ticker.tick(now: stopMoment + 9_000_000)
        ticker.ending(at: stopMoment)
        let end = try #require(await ticker.finish(now: stopMoment + 60_000_000, writeWaitingTicks: true))
        #expect(writer()?.finishedAt == .some(lastTickBeforeTheStop))
        #expect(end.file.end == grid.seconds(ofTick: lastTickBeforeTheStop + 1))
        #expect(end.file.end == 37.9)
    }

    /// A file whose first frame came after the stop moment ends at its start, one frame long, never before it (the probe:
    /// first frame 40 ms after the stop moment, one tick written before the ticker is told of the stop).
    @Test func aFileWhoseFirstFrameCameAfterTheStopMomentEndsAtItsStart() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: stopMoment + 40_000_000, arrivedAt: stopMoment + 40_000_000)
        _ = ticker.tick(now: stopMoment + 80_000_000)
        let firstTick = try #require(writer()?.written.first)
        ticker.ending(at: stopMoment)
        let end = try #require(await ticker.finish(now: stopMoment + 120_000_000, writeWaitingTicks: true))
        #expect(writer()?.finishedAt == .some(firstTick))
        #expect(end.file.end == grid.seconds(ofTick: firstTick + 1))
    }

    @Test func aStillScreensFileEndsAtTheFirstTickBoundaryAtOrAfterTheStopMoment() async throws {
        let (ticker, writer) = ticker()
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        _ = ticker.tick(now: stopMoment - 1_000_000)
        ticker.ending(at: stopMoment)
        _ = ticker.tick(now: grid.time(ofTick: lastTickBeforeTheStop + 1))
        let end = try #require(await ticker.finish(now: grid.time(ofTick: lastTickBeforeTheStop + 2), writeWaitingTicks: true))
        #expect(writer()?.written.last == lastTickBeforeTheStop)
        #expect(end.file.end == grid.seconds(ofTick: lastTickBeforeTheStop + 1))
    }

    @Test func aCamerasFileEndsAtTheFirstTickBoundaryAtOrAfterTheStopMoment() async throws {
        nonisolated(unsafe) var made: StandInWriter?
        let ticker = VideoFileTicker<RecordingManifest.CameraFile>(
            captureStart: 0, decisionDelay: RecorderValues.cameraDecisionDelay, drainTimeout: .milliseconds(50)) { firstTick throws(VideoFileWriterError) in
            let writer = StandInWriter(firstTick: firstTick)
            made = writer
            return (writer, RecordingManifest.CameraFile(
                name: "c.mov", camera: "C", cameraUniqueID: "U", frameSize: FrameSize(width: 16, height: 16),
                start: TickGrid.recording.seconds(ofTick: firstTick), timecode: "00:00:00:00"))
        }
        _ = ticker.receive(frame, capturedAt: 0, arrivedAt: 0)
        ticker.ending(at: stopMoment)
        _ = ticker.receive(frame, capturedAt: stopMoment + 20_000_000, arrivedAt: stopMoment + 25_000_000)
        let end = try #require(await ticker.finish(now: stopMoment + 60_000_000, writeWaitingTicks: true))
        #expect(made?.written.last == lastTickBeforeTheStop)
        #expect(end.file.end == grid.seconds(ofTick: lastTickBeforeTheStop + 1))
    }

    @Test func aWriterThatCannotBeCreatedEndsTheCapture() {
        let ticker = VideoFileTicker<RecordingManifest.ScreenFile>(captureStart: 0) { _ throws(VideoFileWriterError) in
            throw VideoFileWriterError(description: "cannot create f.mov", isDiskFull: false)
        }
        #expect(ticker.receive(frame, capturedAt: 0, arrivedAt: 0) == .ended(.writerFailed("cannot create f.mov")))
    }

    @Test func noFileNoEnd() async {
        let (ticker, _) = ticker()
        #expect(await ticker.finish(now: 0, writeWaitingTicks: true) == nil)
    }
}

/// Stopping a stream while it is still starting.
@Suite struct StreamLifecycleTests {
    final class StandInStream: CaptureStream, @unchecked Sendable {
        private let lock = NSLock()
        private var events: [String] = []
        private var release: CheckedContinuation<Void, Never>?
        private var startedWaiting: CheckedContinuation<Void, Never>?
        var log: [String] { lock.withLock { events } }

        func startCapture() async throws {
            lock.withLock { events.append("start begun") }
            await withCheckedContinuation { continuation in
                lock.withLock {
                    release = continuation
                    startedWaiting?.resume()
                    startedWaiting = nil
                }
            }
            lock.withLock { events.append("started") }
        }

        func stopCapture() async throws {
            lock.withLock { events.append("stopped") }
        }

        func waitUntilStarting() async {
            await withCheckedContinuation { continuation in
                lock.withLock {
                    if release != nil { continuation.resume() } else { startedWaiting = continuation }
                }
            }
        }

        func finishStarting() {
            lock.withLock { release }?.resume()
        }
    }

    @Test func aStreamStoppedWhileItStartsIsStoppedOnceStarted() async throws {
        let lifecycle = StreamLifecycle()
        let stream = StandInStream()
        let starting = Task { try await lifecycle.start(stream) }
        await stream.waitUntilStarting()
        await lifecycle.stop()
        stream.finishStarting()
        try await starting.value
        #expect(stream.log == ["start begun", "started", "stopped"])
    }

    @Test func aStreamStartedAfterTheStopNeverStarts() async throws {
        let lifecycle = StreamLifecycle()
        await lifecycle.stop()
        let stream = StandInStream()
        try await lifecycle.start(stream)
        #expect(stream.log.isEmpty)
    }

    @Test func aRunningStreamIsStoppedOnce() async throws {
        let lifecycle = StreamLifecycle()
        let stream = StandInStream()
        let starting = Task { try await lifecycle.start(stream) }
        await stream.waitUntilStarting()
        stream.finishStarting()
        try await starting.value
        await lifecycle.stop()
        await lifecycle.stop()
        #expect(stream.log == ["start begun", "started", "stopped"])
    }
}
