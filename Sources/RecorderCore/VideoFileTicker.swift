import CoreVideo
import Foundation
import Synchronization
import RecorderLogic

/// What a video file needs of its writer; `VideoFileWriter` in a
/// recording, a stand-in in tests.
public protocol VideoFileWriting: AnyObject {
    var firstTick: Int64 { get }
    /// False when the writer is not ready, so the tick waits.
    func append(_ frame: CVPixelBuffer, tick: Int64) throws(VideoFileWriterError) -> Bool
    /// False when the guide track is not ready, so the samples wait.
    func appendGuide(_ guide: GuideTrack, _ channels: [[Float]], at position: Int64) throws(VideoFileWriterError) -> Bool
    func finish(lastTick: Int64?) async throws(VideoFileWriterError)
}

/// How a video file ended, for the recording manifest: its entry with
/// its end, state and late frames, the writer's error, if any, and the
/// guide tracks that end before its video. A file whose writer failed
/// ends where the file really ends; `failedAt` is the end its writer was
/// given, the time of the failure, and `lost` says what the file lacks (D66).
public struct VideoFileEnd<File: VideoFileEntry>: Equatable, Sendable {
    public var file: File
    public var error: VideoFileWriterError?
    public var guideTracksCut: [GuideTrackCut] = []
    public var failedAt: Double?
    public var lost: String?
}

/// A guide track that ends before its video file's video, and why.
public struct GuideTrackCut: Equatable, Sendable {
    public enum Why: Equatable, Sendable {
        /// The samples of its last mix were no longer there.
        case samplesGone
        /// The writer did not take its last samples within the drain timeout.
        case writerTimedOut
    }

    public var guide: GuideTrack
    public var why: Why

    public init(guide: GuideTrack, why: Why) {
        self.guide = guide
        self.why = why
    }
}

/// A video file's last mix: the hand-overs that reached it while it
/// ended, then a peek per guide track at the samples the feed has not
/// mixed yet, up to the end of its video.
public struct GuideLastMix: Sendable {
    public struct Chunk: Sendable {
        public var guide: GuideTrack
        public var channels: [[Float]]
        public var positionFromStart: Int64

        public init(guide: GuideTrack, channels: [[Float]], positionFromStart: Int64) {
            self.guide = guide
            self.channels = channels
            self.positionFromStart = positionFromStart
        }
    }

    public struct Peek: Sendable {
        public var start: Int64
        public var channels: [[Float]]

        public init(start: Int64, channels: [[Float]]) {
            self.start = start
            self.channels = channels
        }
    }

    public var pending: [Chunk]
    public var peeks: [GuideTrack: Peek]

    public init(pending: [Chunk], peeks: [GuideTrack: Peek]) {
        self.pending = pending
        self.peeks = peeks
    }
}

/// One video file's ticks: a screen's frames that passed the screen check,
/// or a camera's frames, go in, every tick writes the newest, and at the end
/// the file is finalized. Not thread-safe: the capture's queue uses it, and
/// once the capture ends only `finish` does.
public final class VideoFileTicker<File: VideoFileEntry> {
    public typealias MakeWriter = (_ firstTick: Int64) throws(VideoFileWriterError)
        -> (writer: any VideoFileWriting, entry: File)

    public enum Outcome: Equatable, Sendable {
        case none
        case fileStarted(File)
        case ended(VideoStreamEnd)
    }

    private let makeWriter: MakeWriter
    private let drainTimeout: Duration
    private var ticks: TickLoop<CVPixelBuffer>
    private var writer: (any VideoFileWriting)?
    private var entry: File?
    /// The writer's first error, for the manifest and the person.
    private var writerError: VideoFileWriterError?
    /// Per guide track, the end of the samples received, from t0.
    private var guidesReceivedUpTo: [GuideTrack: Int64] = [:]
    /// Guide track samples waiting for the writer, by their position in the file.
    private var waitingGuides: [(guide: GuideTrack, position: Int64, channels: [[Float]])] = []
    /// At most this many hand-overs wait per guide track; older ones are dropped.
    private let guideWaitBound = Int(RecorderValues.audioWaitBoundSeconds * 1000 / Int(RecorderValues.guideTrackInterval.nanoseconds / 1_000_000))

    /// How long the end waits for the writer: as long as ticks may wait (D53).
    /// The current file's frames repeated for lateness and placed late so far.
    public var lateness: (repeated: Int, placedLate: Int) { (ticks.framesRepeatedForLateness, ticks.framesPlacedLate) }

    public static var defaultDrainTimeout: Duration { .seconds(RecorderValues.videoFileLateTickSeconds) }

    /// `captureStart` in nanoseconds from t0: the file's first tick is
    /// never before it; `decisionDelay`: how long a tick waits for a frame
    /// captured after its middle (`TickLoop`), none for a screen, `RecorderValues.cameraDecisionDelay` for a camera.
    /// `startGate`: no file starts before the common start; until it is decided only the newest frame is kept (D94).
    /// `keepsFrameCaptureTimes`: each file's entry gets its frames' capture times (a calibration run's, `TickLoop`).
    public init(
        captureStart: Int64, decisionDelay: Duration = .zero, drainTimeout: Duration = defaultDrainTimeout,
        startGate: StartGate = .open, keepsFrameCaptureTimes: Bool = false, makeWriter: @escaping MakeWriter
    ) {
        self.keepsFrameCaptureTimes = keepsFrameCaptureTimes
        self.makeWriter = makeWriter
        self.drainTimeout = drainTimeout
        self.captureStart = captureStart
        self.decisionDelay = decisionDelay
        self.startGate = startGate
        gateSource = startGate.expect()
        ticks = TickLoop(notBefore: captureStart, decisionDelay: decisionDelay.nanoseconds, keepsFrameCaptureTimes: keepsFrameCaptureTimes)
    }

    private let keepsFrameCaptureTimes: Bool
    private let captureStart: Int64
    private let decisionDelay: Duration
    private let startGate: StartGate
    private let gateSource: Int?
    private var isStarted = false
    /// The newest frame before the common start.
    private var held: (frame: CVPixelBuffer, time: Int64, arrival: Int64)?

    /// A frame to write: a screen's that passed the screen check, or a
    /// camera's, captured at `time` and arrived at `arrival`; the first after the common start starts the file.
    public func receive(_ frame: CVPixelBuffer, capturedAt time: Int64, arrivedAt arrival: Int64) -> Outcome {
        if !isStarted {
            guard let start = startGate.start(delivered: gateSource, at: arrival) else {
                held = (frame, time, arrival)
                return .none
            }
            begin(at: start)
        }
        ticks.receive(frame, capturedAt: time, arrivedAt: arrival)
        return startWriter()
    }

    /// Whether a frame waits for the common start: a screen that does not change sends no further frame, so its
    /// feed's timer asks with `startIfDue`.
    public var waitsForTheCommonStart: Bool { !isStarted && held != nil }

    /// Starts the file with the held frame once the common start is decided by `now`.
    public func startIfDue(now: Int64) -> Outcome {
        guard waitsForTheCommonStart, let start = startGate.start(delivered: nil, at: now) else { return .none }
        begin(at: start)
        return startWriter()
    }

    /// The tick loop from the common start on, with the frame held until it.
    private func begin(at start: Int64) {
        isStarted = true
        ticks = TickLoop(notBefore: max(captureStart, start), decisionDelay: decisionDelay.nanoseconds, keepsFrameCaptureTimes: keepsFrameCaptureTimes)
        if let stopMoment { ticks.end(before: stopMoment) }
        // Held, it arrived before the common start, so it was there then, whatever later display time it carries.
        if let held { ticks.receive(held.frame, capturedAt: min(held.time, held.arrival), arrivedAt: held.arrival) }
        held = nil
    }

    private func startWriter() -> Outcome {
        guard writer == nil, let firstTick = ticks.firstTick else { return .none }
        do {
            let made = try makeWriter(firstTick)
            writer = made.writer
            entry = made.entry
            return .fileStarted(made.entry)
        } catch {
            writerError = error
            return .ended(error.isDiskFull ? .diskFull : .writerFailed(error.detail))
        }
    }

    /// The recording's stop moment: no tick at or after it is written.
    public func ending(at endAt: Int64) {
        stopMoment = endAt
        ticks.end(before: endAt)
    }

    private var stopMoment: Int64?

    /// The last tick written, but not after the last one before the stop moment: a feed's timer can write a tick
    /// between the stop moment and `ending(at:)`, and that one must not lengthen the file. A file that started after
    /// the stop moment ends at its first tick.
    private var lastTickWithinTheStop: Int64? {
        guard let written = ticks.lastWrittenTick else { return nil }
        guard let stopMoment, let lastBefore = ticks.grid.lastTick(atOrBefore: stopMoment - 1) else { return written }
        return min(written, max(lastBefore, ticks.firstTick ?? lastBefore))
    }

    /// Writes the ticks decided by `now`, at the file's end with
    /// `waitingForLateFrames` false all due by then; why the file must end, if it must.
    public func tick(now: Int64, waitingForLateFrames: Bool = true) -> VideoStreamEnd? {
        guard let writer else { return nil }
        do {
            let outcome = try ticks.advance(to: now, waitingForLateFrames: waitingForLateFrames) { tick, frame in
                try writer.append(frame, tick: tick)
            }
            if outcome == .writerFellBehind { return .writerFellBehind }
        } catch {
            return failed(error)
        }
        return writeGuides(writer)
    }

    /// Guide track samples, one array per channel, the first at
    /// `positionFromStart` samples from t0: the part within the file goes
    /// to the writer, the part before its first tick is dropped.
    public func receiveGuide(_ guide: GuideTrack, _ channels: [[Float]], positionFromStart: Int64) -> VideoStreamEnd? {
        guard let writer, writerError == nil else { return nil }
        let fileStart = writer.firstTick * Int64(RecorderValues.audioSampleRate) / Int64(ticks.grid.framesPerSecond)
        let before = Int(max(0, fileStart - positionFromStart))
        guard let count = channels.first?.count, count > before else { return nil }
        guidesReceivedUpTo[guide] = max(guidesReceivedUpTo[guide] ?? 0, positionFromStart + Int64(count))
        waitingGuides.append((guide, positionFromStart + Int64(before) - fileStart, channels.map { Array($0[before...]) }))
        if waitingGuides.count(where: { $0.guide == guide }) > guideWaitBound,
           let oldest = waitingGuides.firstIndex(where: { $0.guide == guide }) {
            waitingGuides.remove(at: oldest)
        }
        return writeGuides(writer)
    }

    private func writeGuides(_ writer: any VideoFileWriting) -> VideoStreamEnd? {
        do {
            while let first = waitingGuides.first {
                guard try writer.appendGuide(first.guide, first.channels, at: first.position) else { return nil }
                waitingGuides.removeFirst()
            }
        } catch {
            return failed(error)
        }
        return nil
    }

    private func failed(_ error: any Error) -> VideoStreamEnd {
        let error = error as? VideoFileWriterError
            ?? VideoFileWriterError(detail: ErrorDetail(error), isDiskFull: false)
        writerError = writerError ?? error
        return error.isDiskFull ? .diskFull : .writerFailed(error.detail)
    }

    /// Ends the file: writes the ticks due by `now` and, with
    /// `writeWaitingTicks`, those still waiting, for at most the drain
    /// timeout on a clock that does not count sleep, and the guide tracks
    /// up to the video's end from `lastMix`, given that end (the capture's
    /// `lastMix` first waits up to `audioWaitBoundSeconds` for its sources'
    /// sound up to that end), each joined
    /// into one buffer that waits for the writer as long again; then always
    /// finalizes. A guide track whose last mix has a hole after what the
    /// file received is written up to the hole, never filled with silence,
    /// and one the writer does not take in time is not written further:
    /// both are `guideTracksCut`. A file ended by a failure gets no last
    /// mix. Nil when no file had started.
    public func finish(
        now: Int64, writeWaitingTicks: Bool,
        lastMix: (_ videoEnd: Int64) async -> GuideLastMix = { _ in GuideLastMix(pending: [], peeks: [:]) }
    ) async -> VideoFileEnd<File>? {
        if !isStarted { startGate.withdraw(gateSource, at: now) }
        guard let writer, var file = entry else { return nil }
        var cut: [GuideTrackCut] = []
        if writerError == nil, writeWaitingTicks {
            _ = tick(now: now, waitingForLateFrames: false)
            if writerError == nil { await drain(writer) }
            if writerError == nil, let lastTick = lastTickWithinTheStop {
                let perTick = Int64(RecorderValues.audioSampleRate) / Int64(ticks.grid.framesPerSecond)
                let videoEnd = (lastTick + 1) * perTick
                let fileStart = writer.firstTick * perTick
                let last = await lastMix(videoEnd)
                for guide in [GuideTrack.audioInputs, .systemAudio] {
                    var parts = last.pending.filter { $0.guide == guide }.map { (start: $0.positionFromStart, channels: $0.channels) }
                    if let peek = last.peeks[guide] { parts.append((peek.start, peek.channels)) }
                    let from = guidesReceivedUpTo[guide] ?? fileStart
                    let joined = Self.joined(parts, from: from, upTo: videoEnd)
                    if joined.hasHole { cut.append(GuideTrackCut(guide: guide, why: .samplesGone)) }
                    guard let count = joined.channels.first?.count, count > 0 else { continue }
                    guidesReceivedUpTo[guide] = from + Int64(count)
                    // One buffer, so the bound on waiting hand-overs drops none of it.
                    waitingGuides.append((guide, from - fileStart, joined.channels))
                }
            }
            if writerError == nil {
                await drainGuides(writer)
                for guide in [GuideTrack.audioInputs, .systemAudio]
                where waitingGuides.contains(where: { $0.guide == guide }) && !cut.contains(where: { $0.guide == guide }) {
                    cut.append(GuideTrackCut(guide: guide, why: .writerTimedOut))
                }
            }
        }
        waitingGuides = []
        do {
            try await writer.finish(lastTick: lastTickWithinTheStop)
            file.state = .finalized
        } catch {
            writerError = writerError ?? error
            file.state = .notFinalized
        }
        file.end = ticks.grid.seconds(ofTick: (lastTickWithinTheStop ?? writer.firstTick - 1) + 1)
        file.framesRepeatedForLateness = ticks.framesRepeatedForLateness
        file.frameCaptureTimes = ticks.frameCaptureTimes?.map { Double($0) / 1_000_000_000 }
        if ticks.decisionDelay > 0, ticks.framesPlacedLate > 0 {
            RecorderLog.detail(
                DetailLine.framesPlacedLate(file: file.name, count: ticks.framesPlacedLate, largestLateArrival: ticks.largestLateArrival),
                category: VideoFileWriter.detailCategory)
        }
        self.writer = nil
        ticks = TickLoop(notBefore: ticks.notBefore, decisionDelay: ticks.decisionDelay, keepsFrameCaptureTimes: keepsFrameCaptureTimes)
        return VideoFileEnd(file: file, error: writerError, guideTracksCut: cut)
    }

    /// The parts of a last mix, in order, joined from the sample position
    /// `from` up to `end`; a part starting after what is joined so far is a
    /// hole, and joining stops there.
    static func joined(_ parts: [(start: Int64, channels: [[Float]])], from: Int64, upTo end: Int64)
        -> (channels: [[Float]], hasHole: Bool) {
        var joined: [[Float]] = []
        var position = from
        for part in parts where position < end {
            guard part.start <= position else { return (joined, true) }
            guard let count = part.channels.first?.count else { continue }
            let skip = Int(min(Int64(count), position - part.start))
            let take = Int(min(Int64(count - skip), end - position))
            guard take > 0 else { continue }
            if joined.isEmpty { joined = Array(repeating: [], count: part.channels.count) }
            for channel in joined.indices { joined[channel] += part.channels[channel][skip..<(skip + take)] }
            position += Int64(take)
        }
        return (joined, false)
    }

    private func drainGuides(_ writer: any VideoFileWriting) async {
        let clock = SuspendingClock()
        let deadline = clock.now + drainTimeout
        while writeGuides(writer) == nil, !waitingGuides.isEmpty, writerError == nil, clock.now < deadline {
            try? await clock.sleep(for: .milliseconds(5))
        }
    }

    private func drain(_ writer: any VideoFileWriting) async {
        let clock = SuspendingClock()
        let deadline = clock.now + drainTimeout
        while true {
            let left: Int
            do {
                left = try ticks.drain { tick, frame in try writer.append(frame, tick: tick) }
            } catch {
                _ = failed(error)
                return
            }
            if left == 0 { return }
            if clock.now >= deadline {
                writerError = VideoFileWriterError(
                    description: "the writer took none of the last \(left) ticks within \(drainTimeout)", isDiskFull: false)
                return
            }
            try? await clock.sleep(for: .milliseconds(5))
        }
    }
}

/// What the stream lifecycle needs of a stream; `SCStream` in a recording.
public protocol CaptureStream: AnyObject, Sendable {
    func startCapture() async throws
    func stopCapture() async throws
}

/// Starts and stops a capture's stream once, also when the stop comes while
/// the stream is still starting: a stream started after the stop was asked
/// for is stopped as soon as it runs, and one not started yet never starts.
public final class StreamLifecycle: Sendable {
    private struct State {
        var stopRequested = false
        var stream: (any CaptureStream)?
        var isRunning = false
    }

    private let state = Mutex(State())

    public init() {}

    public func start(_ stream: any CaptureStream) async throws {
        let proceed = state.withLock { state -> Bool in
            guard !state.stopRequested else { return false }
            state.stream = stream
            return true
        }
        guard proceed else { return }
        try await stream.startCapture()
        let stopNow = state.withLock { state -> Bool in
            state.isRunning = true
            return state.stopRequested
        }
        if stopNow {
            try? await stream.stopCapture()
            state.withLock { $0.stream = nil }
        }
    }

    /// Stops the stream if it runs and releases it.
    public func stop() async {
        let running = state.withLock { state -> (any CaptureStream)? in
            guard !state.stopRequested else { return nil }
            state.stopRequested = true
            guard state.isRunning else { return nil }
            defer { state.stream = nil }
            return state.stream
        }
        try? await running?.stopCapture()
    }
}
