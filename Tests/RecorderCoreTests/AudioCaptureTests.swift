import CoreMedia
import Foundation
import RecorderLogic
import Synchronization
import Testing
@testable import RecorderCore

/// An audio capture with a stand-in source and a stand-in writer: what
/// reaches the recording manifest when a file ends, the capture stops, the
/// source is lost or the writer is slow.
@Suite struct AudioCaptureTests {
    final class StandInSource: AudioBufferSource, @unchecked Sendable {
        private var queue: DispatchQueue?
        private var deliver: (@Sendable (CMSampleBuffer) -> Void)?
        private var ended: (@Sendable (AudioTracker.CaptureEnd) -> Void)?

        func start(
            queue: DispatchQueue, deliver: @escaping @Sendable (CMSampleBuffer) -> Void,
            ended: @escaping @Sendable (AudioTracker.CaptureEnd) -> Void
        ) {
            self.queue = queue
            self.deliver = deliver
            self.ended = ended
        }

        private let hang = Mutex<(isHanging: Bool, waiting: CheckedContinuation<Void, Never>?)>((false, nil))

        func stop() async {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let resumeAtOnce = hang.withLock { state in
                    guard state.isHanging else { return true }
                    state.waiting = continuation
                    return false
                }
                if resumeAtOnce { continuation.resume() }
            }
        }

        /// From now on `stop` returns only after `releaseStop`, like a source whose teardown hangs.
        func hangsAtStop() { hang.withLock { $0.isHanging = true } }

        func releaseStop() {
            hang.withLock { state in
                state.isHanging = false
                defer { state.waiting = nil }
                return state.waiting
            }?.resume()
        }

        /// Hands a buffer to the capture on its queue and waits until it took it.
        func send(_ buffer: CMSampleBuffer) {
            queue!.sync { deliver!(buffer) }
        }

        func lose(_ end: AudioTracker.CaptureEnd) {
            ended!(end)
        }
    }

    final class StandInWriter: AudioFileWriting, @unchecked Sendable {
        private let state = Mutex<(
            isReady: Bool, refusalsLeft: Int?, samples: Int64, silence: Int64, silences: [Int64], endPosition: Int64??, appends: Int, failsAtAppend: Int?,
            taken: [Int]
        )>((true, nil, 0, 0, [], nil, 0, nil, []))
        private let sound = Mutex<Int64?>(nil)
        /// The first tick of the first file made.
        let firstTick = Mutex<Int64?>(nil)

        /// The position of the first sample taken that is not zero, from the file's first tick.
        var firstSound: Int64? { sound.withLock { $0 } }

        var isReady: Bool {
            get { state.withLock { $0.isReady } }
            set { state.withLock { $0.isReady = newValue } }
        }

        /// Refuses the next `refusals` appends, then takes every one: ready
        /// on an event, never after a time, so a slow machine changes nothing.
        func becomesReady(afterRefusals refusals: Int) {
            state.withLock { $0.refusalsLeft = refusals }
        }

        /// Throws at the `append`th append (1 the first) and every one after it.
        func fails(atAppend append: Int) {
            state.withLock { $0.failsAtAppend = append }
        }

        var refusalsLeft: Int? { state.withLock { $0.refusalsLeft } }
        var appends: Int { state.withLock { $0.appends } }
        var samples: Int64 { state.withLock { $0.samples } }
        var silence: Int64 { state.withLock { $0.silence } }
        /// The samples of each silence append the writer took, in order.
        var silences: [Int64] { state.withLock { $0.silences } }
        /// The samples of each append the writer took, in order.
        var taken: [Int] { state.withLock { $0.taken } }
        var endPosition: Int64?? { state.withLock { $0.endPosition } }

        func append(_ channels: [[Float]], at position: Int64) throws(AudioFileWriterError) -> Bool {
            let fails = state.withLock { state in
                state.appends += 1
                return state.failsAtAppend.map { state.appends >= $0 } ?? false
            }
            if fails { throw AudioFileWriterError(nil, while: "writing a stand-in file") }
            return state.withLock { state in
                if let left = state.refusalsLeft, !state.isReady {
                    state.refusalsLeft = left - 1
                    if left > 0 { return false }
                    state.isReady = true
                }
                guard state.isReady else { return false }
                state.samples += Int64(channels[0].count)
                state.taken.append(channels[0].count)
                if let index = channels[0].firstIndex(where: { $0 != 0 }) {
                    sound.withLock { $0 = $0 ?? position + Int64(index) }
                }
                return true
            }
        }

        func appendSilence(_ count: Int64, at position: Int64) throws(AudioFileWriterError) -> Bool {
            state.withLock { state in
                guard state.isReady else { return false }
                state.silence += count
                state.silences.append(count)
                return true
            }
        }

        func finish(endPosition: Int64?) async throws(AudioFileWriterError) {
            state.withLock { $0.endPosition = .some(endPosition) }
        }
    }

    final class Reported: @unchecked Sendable {
        private let state = Mutex<(
            started: [String], ended: [AudioFileEnd], events: [RecordingEvent], clockDrift: [ClockDriftCorrection.Status],
            end: AudioTracker.CaptureEnd?, noAudio: [Bool]
        )>(([], [], [], [], nil, []))

        var started: [String] { state.withLock { $0.started } }
        var ended: [AudioFileEnd] { state.withLock { $0.ended } }
        var events: [RecordingEvent] { state.withLock { $0.events } }
        var clockDrift: [ClockDriftCorrection.Status] { state.withLock { $0.clockDrift } }
        var captureEnd: AudioTracker.CaptureEnd? { state.withLock { $0.end } }
        var noAudio: [Bool] { state.withLock { $0.noAudio } }

        var reports: AudioCaptureReports {
            AudioCaptureReports(
                fileStarted: { file in self.state.withLock { $0.started.append(file.name) } },
                fileEnded: { end in self.state.withLock { $0.ended.append(end) } },
                event: { event in self.state.withLock { $0.events.append(event) } },
                clockDrift: { status in self.state.withLock { $0.clockDrift.append(status) } },
                noAudio: { isNoAudio in self.state.withLock { $0.noAudio.append(isNoAudio) } },
                ended: { end in self.state.withLock { $0.end = end } })
        }

        /// Waits until `count` file ends were reported, for at most 5 s.
        func waitForFileEnds(_ count: Int) async throws {
            for _ in 0..<500 {
                if ended.count >= count { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            Issue.record("\(ended.count) of \(count) file ends were reported")
            throw CancellationError()
        }

        /// Waits until the capture said it ended, for at most 5 s.
        func waitForCaptureEnd() async throws -> AudioTracker.CaptureEnd {
            for _ in 0..<500 {
                if let end = captureEnd { return end }
                try await Task.sleep(for: .milliseconds(10))
            }
            Issue.record("the capture did not end")
            throw CancellationError()
        }
    }

    private let reading = readClocks()
    /// When the capture is told a buffer arrived, when a test sets it.
    final class Arrival: Sendable {
        let time = Mutex<Int64?>(nil)
    }

    private let arrival = Arrival()
    private let source = StandInSource()
    private let writer = StandInWriter()
    private let reported = Reported()
    private let samplesPerBuffer = 1600
    /// The samples the clock drift correction's resampler holds back until
    /// the next buffer or the capture's end.
    private let heldBack = RecorderValues.clockDriftResamplerTaps / 2

    private func capture(
        _ id: AudioTracker.SourceID = .input("Razer"), drainTimeout: Duration = .seconds(2),
        inputVolume: (@Sendable () -> Double?)? = nil, startGate: StartGate = .open, calibratedDelay: Double? = nil,
        sourceStopBound: Duration = RecorderValues.audioSourceStopBound
    ) -> AudioCapture {
        let context = RecordingContext(
            folder: FileManager.default.temporaryDirectory, started: Date(), timeZone: TimeZone(identifier: "Europe/Berlin")!,
            clock: SharedClock(reading: reading), app: "Multi Screen Recorder (tests)", startGate: startGate)
        let writer = writer
        let arrival = arrival
        let capture = AudioCapture(
            id: id, number: id == .systemAudio ? 0 : 2, name: id == .systemAudio ? "System audio" : "Razer Seiren V3 Mini", source: source, context: context,
            guides: GuideTrackFeed(tracks: [], now: { 0 }), reports: reported.reports, drainTimeout: drainTimeout,
            sourceStopBound: sourceStopBound, now: { arrival.time.withLock { $0 } ?? context.now() }, inputVolume: inputVolume, calibratedDelay: calibratedDelay,
            makeWriter: { _, _, firstTick in
                writer.firstTick.withLock { $0 = $0 ?? firstTick }
                return writer
            })
        capture.start()
        return capture
    }

    /// A buffer of `channels` channels whose first sample is `at` nanoseconds from t0.
    private func buffer(at nanoseconds: Int64, channels: Int = 1, count: Int? = nil, value: Float = 0.25) throws -> CMSampleBuffer {
        let samples = Array(repeating: [Float](repeating: value, count: count ?? samplesPerBuffer), count: channels)
        let time = CMTime(value: CMTimeValue(reading.host) + nanoseconds, timescale: 1_000_000_000)
        return try pcmSample(samples[...], format: pcmFormat(channels: channels), at: time)
    }

    /// The samples of one append to the writer: about 100 ms.
    private let appendSamples = RecorderValues.audioFileAppendSamples

    /// Buffers of a run without gaps until the writer took its first append:
    /// the corrected samples then reach `appendSamples`.
    private var buffersUntilTheFirstAppend: Int { (appendSamples + heldBack) / samplesPerBuffer + 1 }

    /// The nanoseconds of the `index`th buffer of a run without gaps.
    private func time(ofBuffer index: Int) -> Int64 {
        Int64(index * samplesPerBuffer) * 1_000_000_000 / Int64(RecorderValues.audioSampleRate)
    }

    /// The writer takes the waiting samples only after Stop tried twice, so
    /// the end waits for it; the bound is far away, as the bound itself is
    /// `samplesTheWriterNeverTookAreNotCountedAndToldAsLost`'s.
    @Test func samplesStillWaitingAtTheEndAreWrittenBeforeTheFileIsFinalized() async throws {
        let capture = capture(drainTimeout: .seconds(60))
        writer.isReady = false
        for index in 0..<3 { source.send(try buffer(at: time(ofBuffer: index))) }
        #expect(writer.samples == 0)
        writer.becomesReady(afterRefusals: 2)
        await capture.stop()
        #expect(writer.refusalsLeft == -1)
        let ends = reported.ended
        #expect(writer.samples == 3 * Int64(samplesPerBuffer))
        #expect(writer.endPosition == .some(3 * Int64(samplesPerBuffer)))
        let end = try #require(ends.first)
        #expect(ends.count == 1)
        #expect(end.error == nil)
        #expect(end.file.state == .finalized)
        #expect(end.file.end == end.file.start + 0.1)
    }

    /// A source whose stop hangs (replayd's teardown took 15 s in a VM): the file is finalized with the audio up to
    /// the stop moment, and the capture's stop returns after its bound. Polls, so a capture that waits for the source
    /// fails the test instead of hanging it.
    @Test func aSourceWhoseStopHangsDoesNotHoldBackTheFileOrTheStop() async throws {
        let capture = capture(sourceStopBound: .milliseconds(100))
        for index in 0..<3 { source.send(try buffer(at: time(ofBuffer: index))) }
        source.hangsAtStop()
        let stopped = Task { await capture.stop() }
        var finalized = false
        for _ in 0..<500 where !finalized {
            finalized = writer.endPosition != nil
            if !finalized { try await Task.sleep(for: .milliseconds(10)) }
        }
        let returned = Mutex(false)
        Task { await stopped.value; returned.withLock { $0 = true } }
        for _ in 0..<500 where !returned.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(10)) }
        source.releaseStop()
        #expect(finalized)
        #expect(returned.withLock { $0 })
        #expect(writer.endPosition == .some(3 * Int64(samplesPerBuffer)))
        #expect(reported.ended.first?.file.state == .finalized)
    }

    /// The file is finalized before the source is stopped, not after a bounded wait for it: with a bound far longer
    /// than the test, the file is finalized while the capture's stop still waits for the source.
    @Test func theFileIsFinalizedBeforeTheSourceIsStopped() async throws {
        let capture = capture(sourceStopBound: .seconds(60))
        for index in 0..<3 { source.send(try buffer(at: time(ofBuffer: index))) }
        source.hangsAtStop()
        let stopped = Task { await capture.stop() }
        for _ in 0..<500 where writer.endPosition == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(writer.endPosition == .some(3 * Int64(samplesPerBuffer)))
        #expect(reported.ended.first?.file.state == .finalized)
        source.releaseStop()
        await stopped.value
    }

    /// A capture that ends by itself (a lost device) whose source's stop hangs still says it ended, after the bound.
    @Test func aCaptureEndingByItselfSaysSoThoughItsSourcesStopHangs() async throws {
        let capture = capture(sourceStopBound: .milliseconds(100))
        source.send(try buffer(at: time(ofBuffer: 0)))
        source.hangsAtStop()
        source.lose(.disconnected)
        let end = try await reported.waitForCaptureEnd()
        source.releaseStop()
        withExtendedLifetime(capture) {}
        #expect(end == .disconnected)
    }

    @Test func samplesTheWriterNeverTookAreNotCountedAndToldAsLost() async throws {
        let capture = capture(drainTimeout: .milliseconds(50))
        let first = buffersUntilTheFirstAppend
        for index in 0..<first { source.send(try buffer(at: time(ofBuffer: index))) }
        writer.isReady = false
        source.send(try buffer(at: time(ofBuffer: first)))
        await capture.stop()
        let ends = reported.ended
        let end = try #require(ends.first)
        // The first append's samples, all but those held back for the next buffer, were written.
        let written = first * samplesPerBuffer - heldBack
        let lost = samplesPerBuffer + heldBack
        #expect(writer.endPosition == .some(Int64(written)))
        #expect(end.file.end == end.file.start + Double(written) / Double(RecorderValues.audioSampleRate))
        #expect(end.error?.description.contains("\(lost) samples") == true)
        #expect(end.error?.description.contains("lost") == true)
        #expect(end.lostSamples == Int64(lost))
        // A failure (D47): the result is `problems`.
        let event = try #require(end.events.first)
        #expect(end.events.count == 1)
        #expect(event.event == .audioFileWriterFellBehind)
        #expect(event.event.isFailure)
        #expect(event.audioSource == "Razer Seiren V3 Mini")
        #expect(event.error == end.error?.description)
        #expect(event.at == (end.file.end! * 1000).rounded() / 1000)
    }

    @Test func aFileEndWithNothingLostHasNoEvent() async throws {
        let capture = capture()
        source.send(try buffer(at: 0))
        await capture.stop()
        let ends = reported.ended
        #expect(ends.first?.lostSamples == 0)
        #expect(ends.first?.events.isEmpty == true)
    }

    @Test func theInboxGivesTheReportsInOrderOnce() {
        let inbox = AudioReportInbox()
        inbox.post(.event(RecordingEvent(at: 0, event: .audioInputGap, audioSource: "A"), .input("A")))
        inbox.post(.event(RecordingEvent(at: 1_000_000, event: .audioInputGap, audioSource: "B"), .input("B")))
        let taken = inbox.take().map { report -> String? in
            if case .event(let event, _) = report { event.audioSource } else { nil }
        }
        #expect(taken == ["A", "B"])
        #expect(inbox.take().isEmpty)
    }

    @Test func stopEndsEveryFileOfTheCapture() async throws {
        let capture = capture()
        source.send(try buffer(at: 0))
        // A gap over the longest filled gap ends the file and starts a new one.
        source.send(try buffer(at: 2_000_000_000))
        #expect(reported.events.map(\.event) == [.audioInputGap])
        #expect(reported.events.first?.audioSource == "Razer Seiren V3 Mini")
        #expect(reported.started.count == 2)
        await capture.stop()
        let ends = reported.ended
        // Each file finishes in its own task, so the order of their ends is not promised.
        #expect(ends.count == reported.started.count)
        #expect(ends.map(\.file.name).sorted() == reported.started.sorted())
        #expect(ends.allSatisfy { $0.file.state == .finalized })
    }

    /// One route only: a file end reported twice would be applied twice,
    /// its `audio file writer fell behind` written and told twice.
    @Test func everyFileEndIsReportedOnceThroughItsReports() async throws {
        let capture = capture(drainTimeout: .milliseconds(10))
        source.send(try buffer(at: 0))
        source.send(try buffer(at: 2_000_000_000))
        // The first file's samples, gathered for an append, are written as it ends; the writer stays ready until then.
        try await reported.waitForFileEnds(1)
        writer.isReady = false
        source.send(try buffer(at: 2_000_000_000 + time(ofBuffer: 1)))
        await capture.stop()
        #expect(reported.ended.map(\.file.name) == reported.started)
        #expect(reported.ended.flatMap(\.events).map(\.event) == [.audioFileWriterFellBehind])
    }

    @Test func aCaptureThatEndsByItselfReportsEachFileEndOnce() async throws {
        let capture = capture()
        source.send(try buffer(at: 0))
        source.lose(.disconnected)
        _ = try await reported.waitForCaptureEnd()
        withExtendedLifetime(capture) {}
        #expect(reported.ended.map(\.file.name) == reported.started)
    }

    @Test func aGapFilledWithSilenceGoesToTheWriterAsSilence() async throws {
        let capture = capture()
        source.send(try buffer(at: 0))
        source.send(try buffer(at: time(ofBuffer: 1) + 100_000_000))
        await capture.stop()
        #expect(writer.samples == 2 * Int64(samplesPerBuffer))
        #expect(writer.endPosition == .some(2 * Int64(samplesPerBuffer) + 4800))
    }

    @Test func aLostSourceEndsTheCaptureWithItsFileEnds() async throws {
        let capture = capture()
        source.send(try buffer(at: 0))
        source.lose(.disconnected)
        let end = try await reported.waitForCaptureEnd()
        let files = reported.ended
        withExtendedLifetime(capture) {}
        #expect(end == .disconnected)
        #expect(files.map(\.file.name) == reported.started)
        #expect(files.first?.file.state == .finalized)
    }

    @Test func systemAudioThatIsNotStereoIsACaptureFailure() async throws {
        let capture = capture(.systemAudio)
        source.send(try buffer(at: 0, channels: 1))
        let end = try await reported.waitForCaptureEnd()
        let files = reported.ended
        withExtendedLifetime(capture) {}
        #expect(end == .captureFailed("the system audio came with 1 channels instead of 2"))
        #expect(files.isEmpty)
    }

    /// The capture ends at the buffer that pushes the waiting samples over
    /// the audio wait bound; the correction's held-back samples are dropped,
    /// not added to the waiting ones.
    @Test func aWriterThatTakesNothingForTheAudioWaitBoundFellBehind() async throws {
        let capture = capture(drainTimeout: .milliseconds(10))
        writer.isReady = false
        let bound = RecorderValues.audioWaitBoundSeconds * RecorderValues.audioSampleRate
        // The first buffer whose corrected samples go over the bound, and one more.
        let sent = (bound + heldBack) / samplesPerBuffer + 1
        for index in 0...sent { source.send(try buffer(at: time(ofBuffer: index))) }
        let end = try await reported.waitForCaptureEnd()
        let files = reported.ended
        withExtendedLifetime(capture) {}
        #expect(end == .writerFellBehind)
        #expect(files.first?.error?.description.contains("lost") == true)
        #expect(files.first?.lostSamples == Int64(sent * samplesPerBuffer - heldBack))
    }

    /// Every sample goes through the clock drift correction; the samples it
    /// holds back reach the file at Stop.
    @Test func theFileEndCarriesItsClockDriftCorrection() async throws {
        let capture = capture()
        let sent = buffersUntilTheFirstAppend
        for index in 0..<sent { source.send(try buffer(at: time(ofBuffer: index))) }
        #expect(writer.samples == Int64(sent * samplesPerBuffer - heldBack))
        await capture.stop()
        #expect(writer.samples == Int64(sent * samplesPerBuffer))
        let end = try #require(reported.ended.first)
        // Too short for a clock drift; the correction is known.
        #expect(end.file.clockDriftPpm == nil)
        #expect(end.file.clockDriftCorrection != nil)
        // The status is reported from the first buffer on.
        #expect(reported.clockDrift.first?.clockDriftPpm == nil)
    }

    @Test func aChannelCountChangeEndsTheFileWithAllItsSamples() async throws {
        let capture = capture()
        source.send(try buffer(at: 0))
        source.send(try buffer(at: time(ofBuffer: 1), channels: 2))
        #expect(reported.started.count == 2)
        await capture.stop()
        #expect(writer.samples == 2 * Int64(samplesPerBuffer))
        #expect(reported.ended.map(\.file.channels).sorted { "\($0)" < "\($1)" } == [.mono(1), .mono(2)])
    }

    // MARK: Clock drift

    /// A device 500 ppm slow, its buffers arriving 5 ms after their
    /// timestamps plus what its clock lost: each buffer is sent with that
    /// arrival, and the same buffers go through `expected`, a correction
    /// of the test's own.
    private func sendDrifting(
        _ count: Int, from first: Int, after gap: Int64 = 0, to expected: inout ClockDriftCorrection
    ) throws {
        for index in first..<(first + count) {
            try sendDrifting(at: time(ofBuffer: index) + gap, count: samplesPerBuffer, to: &expected)
        }
    }

    /// The gap `expected` found before the buffer, if any.
    @discardableResult
    private func sendDrifting(at nanoseconds: Int64, count: Int, to expected: inout ClockDriftCorrection) throws -> ClockDriftCorrection.Gap? {
        let time = SharedClock(reading: reading).sinceStart(host: reading.host + UInt64(nanoseconds))
        let arrived = time + 5_000_000 + time / 2000
        let gap = expected.correct([[Float](repeating: 0.25, count: count)], at: time, arrival: arrived).gap
        arrival.time.withLock { $0 = arrived }
        source.send(try buffer(at: nanoseconds, count: count))
        return gap
    }

    /// The status goes to the recorder at the first buffer and then about
    /// once a second of arrivals (`ClockDriftScheduleTests` has the
    /// `--debug` block's cadence).
    @Test func theClockDriftStatusIsReportedAboutOnceASecond() async throws {
        let capture = capture()
        var expected = ClockDriftCorrection()
        // 25 s of buffers of 1600 samples.
        try sendDrifting(750, from: 0, to: &expected)
        let reports = reported.clockDrift
        #expect((25...26).contains(reports.count), "\(reports.count) reports")
        #expect(reports.last?.clockDriftPpm != nil)
        await capture.stop()
    }

    /// A file's clock drift is the one shown at its end, its correction
    /// what was added during it: the second file's counts from its own
    /// start, and leaves out nothing of the first's. The drift added at
    /// the gap that ended the first file is no file's.
    @Test func eachFileCarriesTheCorrectionAddedDuringIt() async throws {
        let capture = capture()
        var expected = ClockDriftCorrection()
        try sendDrifting(600, from: 0, to: &expected)
        // A gap of 2 s ends the file; the correction's tail goes to it. The
        // first buffer after it, of 1 s, adds about 0.3 ms, none of it the first file's.
        let atGap = expected.applied
        let gap = try #require(try sendDrifting(at: time(ofBuffer: 600) + 2_000_000_000, count: 30 * samplesPerBuffer, to: &expected))
        // 500 ppm over the 2 s gap: about 1 ms.
        #expect(abs(gap.drift - 0.001) < 0.0001, "\(gap.drift * 1000) ms")
        #expect(expected.applied - atGap - gap.drift > 0.0002, "\((expected.applied - atGap - gap.drift) * 1000) ms")
        try sendDrifting(570, from: 630, after: 2_000_000_000, to: &expected)
        await capture.stop()
        _ = expected.flush()
        let ends = reported.ended.sorted { $0.file.start < $1.file.start }
        try #require(ends.count == 2)
        let first = try #require(ends[0].file.clockDriftCorrection)
        let second = try #require(ends[1].file.clockDriftCorrection)
        let rounded = { (seconds: Double) in (seconds * 10_000).rounded() / 10_000 }
        #expect(atGap > 0.003, "\(atGap * 1000) ms at the gap")
        #expect(first == rounded(atGap))
        #expect(second == rounded(expected.applied - atGap - gap.drift))
        #expect(ends[1].file.clockDriftPpm == (expected.status.clockDriftPpm.map { ($0 * 10).rounded() / 10 }))
        #expect(ends[1].file.clockDriftPpm != nil)
    }

    /// A gap filled with silence stays in its file, and so does the drift
    /// added at it, as longer silence.
    @Test func aFilledGapsDriftIsInItsFile() async throws {
        let capture = capture()
        var expected = ClockDriftCorrection()
        try sendDrifting(600, from: 0, to: &expected)
        let gap = try #require(try sendDrifting(at: time(ofBuffer: 600) + 500_000_000, count: samplesPerBuffer, to: &expected))
        #expect(abs(gap.drift - 0.00025) < 0.00005, "\(gap.drift * 1000) ms")
        try sendDrifting(299, from: 601, after: 500_000_000, to: &expected)
        await capture.stop()
        _ = expected.flush()
        let ends = reported.ended
        try #require(ends.count == 1)
        #expect(ends[0].file.clockDriftCorrection == (expected.applied * 10_000).rounded() / 10_000)
    }

    /// A capture that ends by itself writes the correction's held-back samples.
    @Test func aCaptureThatEndsByItselfWritesTheCorrectionsTail() async throws {
        let capture = capture()
        let sent = buffersUntilTheFirstAppend
        for index in 0..<sent { source.send(try buffer(at: time(ofBuffer: index))) }
        #expect(writer.samples == Int64(sent * samplesPerBuffer - heldBack))
        source.lose(.disconnected)
        _ = try await reported.waitForCaptureEnd()
        withExtendedLifetime(capture) {}
        #expect(writer.samples == Int64(sent * samplesPerBuffer))
    }

    /// A writer that failed ends the capture without the tail, and a Stop
    /// racing after that neither writes it nor opens a file.
    /// The buffers start 0.5 ms after a tick, so the tail would cross the
    /// next tick and open a file.
    @Test func aFailedWriterEndsTheCaptureWithoutItsTail() async throws {
        let capture = capture()
        // The first buffer ends before the first tick, so one more buffer is needed for the first append.
        writer.fails(atAppend: 1)
        for index in 0...buffersUntilTheFirstAppend { source.send(try buffer(at: 500_000 + time(ofBuffer: index))) }
        let end = try await reported.waitForCaptureEnd()
        let samples = writer.samples
        guard case .writerFailed(let error) = end else {
            Issue.record("the capture ended with \(end)")
            return
        }
        #expect(error.text.contains("writing a stand-in file"))
        await capture.stop()
        #expect(writer.appends == 1)
        #expect(writer.samples == samples)
        #expect(reported.started.count == 1)
        #expect(reported.ended.count == 1)
    }

    /// The file a failed writer ends is told by the capture's failure event,
    /// not by a problem of its own on standard error (D65); a stop's is not.
    @Test func aFileEndedByAFailedCaptureIsToldByItsEvent() async throws {
        let failing = capture()
        writer.fails(atAppend: 1)
        for index in 0...buffersUntilTheFirstAppend { source.send(try buffer(at: 500_000 + time(ofBuffer: index))) }
        _ = try await reported.waitForCaptureEnd()
        await failing.stop()
        #expect(reported.ended.first?.endedByFailedCapture == true)
        #expect(reported.ended.first?.toldByAnEvent == true)
    }

    @Test func aFileEndedByAStopIsNotToldByAnEvent() async throws {
        let capture = capture()
        source.send(try buffer(at: 0))
        await capture.stop()
        #expect(reported.ended.first?.endedByFailedCapture == false)
        #expect(reported.ended.first?.toldByAnEvent == false)
    }

    @Test func lostSamplesAreToldByTheirEvent() {
        let file = RecordingManifest.AudioFile(
            name: "a.mov", audioSource: "Mic", audioSourceUID: "u", channels: .mono(1), start: 0, timecode: "t")
        #expect(AudioFileEnd(file: file, error: nil, lostSamples: 5).toldByAnEvent)
        #expect(!AudioFileEnd(file: file, error: AudioFileWriterError(nil, while: "x"), lostSamples: 0).toldByAnEvent)
    }

    /// The tail at a gap pushes the waiting samples over the audio wait
    /// bound: the capture ends, and nothing after the gap starts a file.
    @Test func aTailThatEndsTheCaptureWritesNothingAfterIt() async throws {
        let capture = capture(drainTimeout: .milliseconds(10))
        writer.isReady = false
        let bound = RecorderValues.audioWaitBoundSeconds * RecorderValues.audioSampleRate
        // Input of the bound plus half the held-back samples: waiting stays
        // within the bound until the tail comes.
        let input = bound + heldBack / 2
        let full = input / samplesPerBuffer
        for index in 0..<full { source.send(try buffer(at: time(ofBuffer: index))) }
        source.send(try buffer(at: time(ofBuffer: full), count: input - full * samplesPerBuffer))
        #expect(reported.captureEnd == nil)
        source.send(try buffer(at: time(ofBuffer: full + 1) + 2_000_000_000))
        let end = try await reported.waitForCaptureEnd()
        withExtendedLifetime(capture) {}
        #expect(end == .writerFellBehind)
        #expect(reported.started.count == 1)
        #expect(reported.ended.count == 1)
    }

    // MARK: Appends of about 100 ms

    /// A microphone's buffers of 512 samples reach the writer in appends of
    /// about 100 ms, not one append per buffer: the appends, not the encoder,
    /// cost the most (backlog item 6). Stop writes the rest.
    @Test func theWriterTakesTheAudioInAppendsOfAbout100Milliseconds() async throws {
        let capture = capture()
        let perBuffer = 512
        let buffers = 200
        for index in 0..<buffers {
            let nanoseconds = Int64(index * perBuffer) * 1_000_000_000 / Int64(RecorderValues.audioSampleRate)
            source.send(try buffer(at: nanoseconds, count: perBuffer))
        }
        let taken = writer.taken
        // Less than one append's samples still wait.
        #expect((0..<appendSamples).contains(buffers * perBuffer - heldBack - taken.reduce(0, +)))
        #expect(taken.count >= 15)
        #expect(taken.allSatisfy { (appendSamples..<appendSamples + perBuffer).contains($0) }, "\(taken)")
        await capture.stop()
        #expect(writer.samples == Int64(buffers * perBuffer))
        #expect(writer.taken.dropLast().allSatisfy { $0 >= appendSamples })
    }

    // MARK: Level meter, input volume and no audio (D69)

    /// Sends the buffers of a run without gaps, each `value` throughout, arriving 1 ms after their time.
    private func send(_ value: Float, buffers: Range<Int>, channels: Int = 1) throws {
        for index in buffers {
            arrival.time.withLock { $0 = time(ofBuffer: index) + 1_000_000 }
            source.send(try buffer(at: time(ofBuffer: index), channels: channels, value: value))
        }
    }

    /// Buffers of exact zeros for the no audio time.
    private var buffersOfNoAudio: Int {
        Int(RecorderValues.noAudioTime.nanoseconds * Int64(RecorderValues.audioSampleRate) / 1_000_000_000) / samplesPerBuffer
    }

    private func kinds(_ events: [RecordingEvent]) -> [RecordingEvent.Kind] { events.map(\.event) }

    @Test func eachIncomingBufferGoesToTheLevelMeter() throws {
        let capture = capture()
        source.send(try buffer(at: 0, value: -0.5))
        source.send(try buffer(at: time(ofBuffer: 1), value: 0.25))
        let level = capture.readLevel(at: time(ofBuffer: 2))
        #expect(level.peak == 0.5)
        #expect(level.hold == 0.5)
        #expect(capture.readLevel(at: time(ofBuffer: 3)).peak == 0)
    }

    @Test func anAudioInputsFileHasItsInputVolumeAtItsStart() async throws {
        let capture = capture(inputVolume: { 0.4567 })
        try send(0.25, buffers: 0..<10)
        await capture.stop()
        #expect(reported.ended.map(\.file.inputVolume) == [0.457])
    }

    @Test func anInputWithNoAudioFromTheStartGetsNoFile() async throws {
        let capture = capture()
        try send(0, buffers: 0..<(buffersOfNoAudio + 30))
        #expect(reported.started.isEmpty)
        #expect(kinds(reported.events) == [.noAudioStarted])
        #expect(reported.events.first?.audioSource == "Razer Seiren V3 Mini")
        #expect(abs(reported.events[0].at - 10) < 0.01, "\(reported.events[0].at)")
        #expect(reported.noAudio == [true])
        await capture.stop()
        #expect(reported.ended.isEmpty)
        #expect(writer.appends == 0)
    }

    /// The new file starts at a tick before the sound, so nothing of it is cut.
    @Test func soundAfterNoAudioStartsAFileWithNothingCut() async throws {
        let capture = capture()
        let quiet = buffersOfNoAudio + 30
        try send(0, buffers: 0..<quiet)
        try send(0.25, buffers: quiet..<(quiet + 20))
        await capture.stop()
        #expect(kinds(reported.events) == [.noAudioStarted, .noAudioStopped])
        #expect(reported.noAudio == [true, false])
        #expect(reported.started.count == 1)
        let soundStarts = Double(time(ofBuffer: quiet)) / 1_000_000_000
        let file = try #require(reported.ended.first?.file)
        #expect(file.start <= soundStarts)
        #expect(soundStarts - file.start < 0.07)
        #expect(try #require(writer.firstSound) > 0)
        #expect(abs(reported.events[1].at - soundStarts) < 0.002, "\(reported.events[1].at)")
    }

    @Test func zerosShorterThanTheNoAudioTimeStayInTheFile() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<10)
        try send(0, buffers: 10..<(10 + buffersOfNoAudio - 10))
        try send(0.25, buffers: (buffersOfNoAudio)..<(buffersOfNoAudio + 10))
        await capture.stop()
        #expect(reported.events.isEmpty)
        #expect(reported.started.count == 1)
        #expect(reported.ended.count == 1)
    }

    /// A pause of exact zeros in the audio held until the common start is no gap: the file starts at the common start
    /// with nothing missing (D94).
    @Test func aPauseInTheAudioHeldUntilTheCommonStartIsNoGap() async throws {
        let capture = capture(startGate: StartGate(minimum: .milliseconds(1000), maximum: .seconds(3)))
        try send(0.25, buffers: 0..<25)
        try send(0, buffers: 25..<29)
        try send(0.25, buffers: 29..<60)
        await capture.stop()
        #expect(reported.events.isEmpty)
        #expect(reported.started.count == 1)
        let file = try #require(reported.ended.first?.file)
        #expect(abs(file.start - 1) < 0.04)
    }

    /// Sound up to 0.9 s, a pause until 1.5 s, sound up to 3 s; the common start at 1 s.
    private func soundWithAPauseAtTheCommonStart(audioInputDelay: Double) throws -> AudioCapture {
        let capture = capture(startGate: StartGate(minimum: .milliseconds(1000), maximum: .seconds(3)), calibratedDelay: audioInputDelay)
        try send(0.25, buffers: 0..<27)
        try send(0, buffers: 27..<45)
        try send(0.25, buffers: 45..<90)
        return capture
    }

    @Test func anInputsFileStartsAtTheCommonStartWithItsSoundThen() async throws {
        let capture = try soundWithAPauseAtTheCommonStart(audioInputDelay: 0)
        await capture.stop()
        let file = try #require(reported.ended.first?.file)
        #expect(abs(file.start - 1) < 0.04)
        let firstSound = Double(try #require(writer.firstSound)) / Double(RecorderValues.audioSampleRate)
        #expect(abs(firstSound - 0.5) < 0.04)
    }

    /// A calibrated input's sound comes its audio input delay late: its file starts with the sound that came then (D94).
    @Test func aCalibratedInputsFileStartsWithTheSoundOfTheCommonStart() async throws {
        let capture = try soundWithAPauseAtTheCommonStart(audioInputDelay: 0.5)
        await capture.stop()
        let file = try #require(reported.ended.first?.file)
        #expect(abs(file.start - 1) < 0.04)
        #expect(file.audioInputDelay == 0.5)
        let firstSound = Double(try #require(writer.firstSound)) / Double(RecorderValues.audioSampleRate)
        #expect(firstSound < 0.01)
    }

    /// A calibrated input's sound is placed earlier by its audio input delay, once: with 0.3 s the pause, 0.9 to 1.5 s
    /// as it came, lies at 0.6 to 1.2 s, so the file from the common start at 1 s starts with 0.2 s of quiet (applied
    /// twice, the pause would end before the common start).
    @Test func aCalibratedInputsSoundIsPlacedEarlierByItsDelayOnce() async throws {
        let capture = try soundWithAPauseAtTheCommonStart(audioInputDelay: 0.3)
        await capture.stop()
        let file = try #require(reported.ended.first?.file)
        #expect(abs(file.start - 1) < 0.04)
        let firstSound = Double(try #require(writer.firstSound)) / Double(RecorderValues.audioSampleRate)
        #expect(abs(firstSound - 0.2) < 0.04)
        // The sound came at 1.5 s; placed earlier by 0.3 s once, it sits at 1.2 s to the millisecond, wherever the file starts.
        #expect(abs(file.start + firstSound - 1.2) < 0.001)
    }

    /// The system audio, calibrated, is placed earlier by its delay as an audio input is, and lists it (D94).
    @Test func aCalibratedSystemAudiosFileStartsWithTheSoundOfTheCommonStart() async throws {
        let capture = capture(.systemAudio, startGate: StartGate(minimum: .milliseconds(1000), maximum: .seconds(3)), calibratedDelay: 0.5)
        try send(0.25, buffers: 0..<27, channels: 2)
        try send(0, buffers: 27..<45, channels: 2)
        try send(0.25, buffers: 45..<90, channels: 2)
        await capture.stop()
        let file = try #require(reported.ended.first?.file)
        #expect(abs(file.start - 1) < 0.04)
        #expect(file.systemAudioDelay == 0.5)
        #expect(file.audioInputDelay == nil)
        let firstSound = Double(try #require(writer.firstSound)) / Double(RecorderValues.audioSampleRate)
        #expect(firstSound < 0.01)
    }

    /// Every file ends at the moment the recording stopped: a calibrated input's with the sound that came its delay later (D94).
    @Test(arguments: [0, 0.5]) func aStopEndsTheFileAtTheStopMoment(delay: Double) async throws {
        let capture = try soundWithAPauseAtTheCommonStart(audioInputDelay: delay)
        await capture.stop(endAt: 2_000_000_000)
        let file = try #require(reported.ended.first?.file)
        let end = try #require(file.end)
        #expect(abs(end - 2) < 0.001)
        #expect(writer.endPosition == .some(Int64(RecorderValues.audioSampleRate)))
    }

    /// Sound after the stop moment starts no file (D94), even one buffer after it, where a file would start with the
    /// zeros before the sound, from before the stop moment.
    @Test(arguments: [1, 5]) func soundAfterTheStopMomentStartsNoFile(buffersBefore: Int) async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<10)
        try send(0, buffers: 10..<(10 + buffersOfNoAudio + 10))
        try await reported.waitForFileEnds(1)
        let restart = 10 + buffersOfNoAudio + 10
        capture.stopping(at: time(ofBuffer: restart - buffersBefore))
        try send(0.25, buffers: restart..<(restart + 10))
        await capture.stop()
        #expect(reported.started.count == 1)
        #expect(reported.ended.count == 1)
    }

    /// A file that ends by itself after the stop moment, before its capture stops, ends at the stop moment (D94).
    @Test func aFileEndingByItselfAfterTheStopMomentEndsThere() async throws {
        let capture = capture()
        capture.stopping(at: time(ofBuffer: 5) + time(ofBuffer: 1) / 2)
        try send(0.25, buffers: 0..<10)
        try send(0, buffers: 10..<(10 + buffersOfNoAudio + 10))
        try await reported.waitForFileEnds(1)
        let file = try #require(reported.ended.first?.file)
        let end = try #require(file.end)
        #expect(abs(end - Double(time(ofBuffer: 5) + time(ofBuffer: 1) / 2) / 1e9) < 0.001, "\(end)")
        await capture.stop()
    }

    /// Lets the stop moment pass for the capture at once, so Stop does not wait for it in real time.
    private func stop(_ capture: AudioCapture, endAt: Int64) async {
        arrival.time.withLock { $0 = endAt + Int64(RecorderValues.audioEndMargin.nanoseconds) + 1_000_000_000 }
        await capture.stop(endAt: endAt)
    }

    private var gapsAtStop: [RecordingEvent] { reported.events.filter { $0.event == .audioInputGap } }

    /// A file still being written at Stop whose sound ends before the stop moment is padded with silence up to it, so
    /// every such file ends at the stop moment (D94); a shortfall beyond the gap tolerance is told as an `audio input gap`
    /// at the stop moment, its `length` the shortfall, as a gap in the middle of a recording is.
    @Test(arguments: [AudioTracker.SourceID.input("Razer"), .systemAudio]) func aFileWhoseSoundEndsBeforeTheStopMomentIsPaddedToItAndTold(
        id: AudioTracker.SourceID
    ) async throws {
        let channels = id == .systemAudio ? 2 : 1
        let capture = capture(id)
        try send(0.25, buffers: 0..<30, channels: channels)
        await stop(capture, endAt: 2_000_000_000)
        let file = try #require(reported.ended.first?.file)
        #expect(abs(try #require(file.end) - 2) < 0.001, "\(String(describing: file.end))")
        #expect(writer.endPosition == .some(Int64(2 * RecorderValues.audioSampleRate)))
        #expect(writer.samples + writer.silence == Int64(2 * RecorderValues.audioSampleRate))
        let gap = try #require(gapsAtStop.first)
        #expect(gapsAtStop.count == 1)
        #expect(abs(gap.at - 2) < 0.0005)
        #expect(abs(try #require(gap.length) - (2 - Double(30 * samplesPerBuffer) / Double(RecorderValues.audioSampleRate))) < 0.002)
    }

    /// A calibrated input's file ends at the stop moment too, its sound shifted earlier by its delay.
    @Test func aCalibratedInputsShortfallIsPaddedAndToldAtTheStopMoment() async throws {
        let capture = try soundWithAPauseAtTheCommonStart(audioInputDelay: 0.5)
        await stop(capture, endAt: 4_000_000_000)
        let file = try #require(reported.ended.first?.file)
        #expect(abs(try #require(file.end) - 4) < 0.001, "\(String(describing: file.end))")
        let gap = try #require(gapsAtStop.first)
        #expect(gapsAtStop.count == 1)
        #expect(abs(gap.at - 4) < 0.0005)
        #expect(abs(try #require(gap.length) - 1.5) < 0.05, "\(String(describing: gap.length))")
    }

    /// A shortfall just above the gap tolerance is told as a gap and padded.
    @Test func aShortfallJustAboveTheGapToleranceIsPaddedAndTold() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<30)
        let endAt = time(ofBuffer: 30) + 40_000_000
        await stop(capture, endAt: endAt)
        #expect(writer.silence > 0)
        #expect(gapsAtStop.count == 1)
        #expect(abs(try #require(gapsAtStop.first?.length) - 0.04) < 0.002)
    }

    /// A shortfall within the gap tolerance is padded and not told: no mid-recording gap that small is either.
    @Test func aShortfallWithinTheGapToleranceIsPaddedAndNotTold() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<30)
        let endAt = time(ofBuffer: 30) + 20_000_000
        await stop(capture, endAt: endAt)
        #expect(writer.silence > 0)
        #expect(writer.endPosition == .some(writer.samples + writer.silence))
        #expect(gapsAtStop.isEmpty, "\(gapsAtStop)")
    }

    /// The padding is silence in chunks of at most `stopPaddingChunk`, so no allocation holds the whole gap.
    @Test func thePaddingToTheStopMomentComesInBoundedChunks() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<30)
        await stop(capture, endAt: 5_000_000_000)
        let chunk = Int64(RecorderValues.audioSampleRate) * RecorderValues.stopPaddingChunk.nanoseconds / 1_000_000_000
        #expect(writer.silences.count > 1)
        #expect(writer.silences.allSatisfy { $0 <= chunk }, "\(writer.silences)")
        #expect(writer.samples + writer.silence == Int64(5 * RecorderValues.audioSampleRate))
    }

    /// A file whose capture delivered nothing for longer than the no audio time before the stop moment is not padded; the
    /// file ends at its last sound and an `audio input gap` event at Stop tells how long the sound was missing.
    @Test func aGapLongerThanTheNoAudioTimeIsNotPaddedToTheStopMoment() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<30)
        let gap = RecorderValues.noAudioTime.nanoseconds + 1_000_000_000
        await stop(capture, endAt: time(ofBuffer: 30) + gap)
        #expect(writer.silence == 0)
        #expect(writer.samples == Int64(30 * samplesPerBuffer))
        let gaps = reported.events.filter { $0.event == .audioInputGap }
        #expect(gaps.count == 1)
        #expect(abs(try #require(gaps.first?.at) - Double(time(ofBuffer: 30) + gap) / 1e9) < 0.0005)
        let told = try #require(gaps.first?.length)
        #expect(abs(told - (Double(gap) / 1e9)) < 0.05, "\(told)")
    }

    /// No audio found at or after the stop moment, nor its end, is told: the recording ended before it (D94).
    @Test func noAudioAtOrAfterTheStopMomentIsNotTold() async throws {
        let capture = capture()
        capture.stopping(at: time(ofBuffer: 5))
        try send(0.25, buffers: 0..<10)
        let quiet = 10 + buffersOfNoAudio + 10
        try send(0, buffers: 10..<quiet)
        try send(0.25, buffers: quiet..<(quiet + 10))
        await capture.stop()
        #expect(reported.events.isEmpty, "\(reported.events)")
        #expect(reported.noAudio.isEmpty)
    }

    /// A microphone calibrated at exactly 0 is listed as calibrated (D94).
    @Test func anInputCalibratedAtZeroListsItsAudioInputDelay() async throws {
        let capture = capture(calibratedDelay: 0)
        try send(0.25, buffers: 0..<10)
        await capture.stop()
        #expect(try #require(reported.ended.first?.file).audioInputDelay == 0)
    }

    @Test func noAudioEndsTheFileAndTheSoundStartsTheNext() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<10)
        try send(0, buffers: 10..<(10 + buffersOfNoAudio + 10))
        try await reported.waitForFileEnds(1)
        let first = try #require(reported.ended.first?.file)
        #expect(first.state == .finalized)
        let noAudioStarts = Double(time(ofBuffer: 10)) / 1_000_000_000 + 10
        #expect(abs(try #require(first.end) - noAudioStarts) < 0.07, "\(String(describing: first.end))")
        let restart = 10 + buffersOfNoAudio + 10
        try send(0.25, buffers: restart..<(restart + 10))
        await capture.stop()
        #expect(kinds(reported.events) == [.noAudioStarted, .noAudioStopped])
        #expect(reported.started.count == 2)
        #expect(reported.ended.count == 2)
    }

    /// Buffers of a gap too long to fill.
    private var buffersOfALongGap: Int {
        Int(RecorderValues.longestFilledAudioGap.nanoseconds * Int64(RecorderValues.audioSampleRate) / 1_000_000_000) / samplesPerBuffer + 20
    }

    /// The samples of zeros before the sound in the buffer that has it: the sound starts partway into a tick.
    private let zerosBeforeTheSound = 700

    /// The leading zeros of a file starting before sound: two ticks.
    private var leadingZeros: Int { 2 * samplesPerBuffer }

    /// A buffer at the `index`th buffer's time whose first `zeros` samples are zero, the rest sound.
    private func buffer(index: Int, zeros: Int, channels: Int = 1) throws -> CMSampleBuffer {
        let one = [Float](repeating: 0, count: zeros) + [Float](repeating: 0.25, count: samplesPerBuffer - zeros)
        let time = CMTime(value: CMTimeValue(reading.host) + time(ofBuffer: index), timescale: 1_000_000_000)
        return try pcmSample(Array(repeating: one, count: channels)[...], format: pcmFormat(channels: channels), at: time)
    }

    /// The first sound at `index` after `zerosBeforeTheSound` samples of zeros, then sound for `buffers` buffers.
    private func sendSound(startingAt index: Int, buffers: Int, channels: Int = 1) throws {
        arrival.time.withLock { $0 = time(ofBuffer: index) + 1_000_000 }
        source.send(try buffer(index: index, zeros: zerosBeforeTheSound, channels: channels))
        try send(0.25, buffers: (index + 1)..<(index + buffers), channels: channels)
    }

    /// The new file's start, in seconds from t0, must lie between the leading zeros and the sound.
    private func expectStart(_ start: Double, forSoundAt index: Int, after zeroBuffers: Int) {
        let rate = Double(RecorderValues.audioSampleRate)
        let sound = Double(time(ofBuffer: index)) / 1_000_000_000 + Double(zerosBeforeTheSound) / rate
        #expect(start <= sound, "\(start) \(sound)")
        #expect(start >= sound - Double(leadingZeros) / rate, "\(start) \(sound)")
        #expect(start >= Double(time(ofBuffer: zeroBuffers)) / 1_000_000_000, "\(start) is before the zeros after the end")
    }

    @Test func aFileEndedByAGapStartsAgainOnlyWithSoundAfterTheZeros() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<10)
        let afterGap = 10 + buffersOfALongGap
        try send(0, buffers: afterGap..<(afterGap + 5))
        let restart = afterGap + 5
        try sendSound(startingAt: restart, buffers: 10)
        await capture.stop()
        #expect(reported.started.count == 2)
        #expect(reported.ended.count == 2)
        #expect(!kinds(reported.events).contains(.noAudioStarted))
        let second = try #require(reported.ended.map(\.file).max { $0.start < $1.start })
        expectStart(second.start, forSoundAt: restart, after: afterGap)
    }

    /// Sound before the stop moment whose file's first tick would come after it starts no file (D94): the system
    /// audio after a gap starts its next file at the tick after its first sample.
    @Test func soundBeforeTheStopMomentWithItsFirstTickAfterItStartsNoFile() async throws {
        let capture = capture(.systemAudio)
        try send(0.25, buffers: 0..<10, channels: 2)
        let afterGap = 10 + buffersOfALongGap
        let soundAt = time(ofBuffer: afterGap) + 5_000_000
        capture.stopping(at: soundAt + 10_000_000)
        arrival.time.withLock { $0 = soundAt + 1_000_000 }
        source.send(try buffer(at: soundAt, channels: 2, value: 0.25))
        await capture.stop()
        #expect(reported.started.count == 1)
        #expect(reported.ended.count == 1)
    }

    @Test func zerosAfterAGapThatEndedTheFileStartNone() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<10)
        let afterGap = 10 + buffersOfALongGap
        try send(0, buffers: afterGap..<(afterGap + 5))
        await capture.stop()
        #expect(reported.started.count == 1)
        #expect(reported.ended.count == 1)
    }

    @Test func aFileEndedByAChannelCountChangeStartsAgainOnlyWithSoundAfterTheZeros() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<10)
        try send(0, buffers: 10..<15, channels: 2)
        try sendSound(startingAt: 15, buffers: 10, channels: 2)
        await capture.stop()
        #expect(reported.started.count == 2)
        let second = try #require(reported.ended.map(\.file).first { $0.channels == .mono(2) })
        expectStart(second.start, forSoundAt: 15, after: 10)
    }

    /// Zeros that reached almost the no audio time, a gap that ended the file, then zeros that would have completed it.
    @Test func noAudioReachedRightAfterAGapThatEndedTheFileIsToldOnce() async throws {
        let capture = capture()
        try send(0.25, buffers: 0..<10)
        let zerosInFile = buffersOfNoAudio - 1
        try send(0, buffers: 10..<(10 + zerosInFile))
        // Half a buffer less than the no audio time in the file; the resampler's delay needs the margin.
        let lastZeros = 10 + zerosInFile
        arrival.time.withLock { $0 = time(ofBuffer: lastZeros) + 1_000_000 }
        source.send(try buffer(at: time(ofBuffer: lastZeros), count: samplesPerBuffer / 2, value: 0))
        let afterGap = lastZeros + 1 + buffersOfALongGap
        // The zeros before the gap count for nothing: the no audio time runs again from the gap.
        let quiet = buffersOfNoAudio + 10
        try send(0, buffers: afterGap..<(afterGap + quiet))
        let restart = afterGap + quiet
        try sendSound(startingAt: restart, buffers: 10)
        await capture.stop()
        #expect(kinds(reported.events).filter { $0 == .noAudioStarted || $0 == .noAudioStopped } == [.noAudioStarted, .noAudioStopped])
        #expect(reported.noAudio == [true, false])
        #expect(reported.started.count == 2)
        let second = try #require(reported.ended.map(\.file).max { $0.start < $1.start })
        expectStart(second.start, forSoundAt: restart, after: afterGap)
    }

    @Test func theSystemAudioIsExcluded() async throws {
        let capture = capture(.systemAudio)
        try send(0, buffers: 0..<(buffersOfNoAudio + 30), channels: 2)
        await capture.stop()
        #expect(reported.events.isEmpty)
        #expect(reported.started.count == 1)
        #expect(reported.ended.first?.file.inputVolume == nil)
    }
}
