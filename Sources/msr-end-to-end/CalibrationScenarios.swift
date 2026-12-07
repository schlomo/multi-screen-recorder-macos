import CoreAudio
import EndToEndLogic
import Foundation

/// The calibration scenarios' runs of `msr calibrate` (docs/design/end-to-end-tests.md, "The calibration scenarios"):
/// the test camera fed at a drawn feed delay, the audio relay playing into the loopback device at a drawn delay,
/// each saved value judged against the truth. The picture delay's truth is picture against picture in the run's own
/// recording: the camera file's frames the feed marked as first showing each flash, less the screen file's flashes
/// (`PictureDelayTruth`), as the feed delay leaves out the feed's capture lag; the audio input delay's is the
/// relay's delay plus how much later its tap stamps what it hears than the output plays it, measured each run from
/// the relay's marks (`TapOffset`) before `msr calibrate` starts, and again after it ends to see whether it moved.
extension Driver {
    struct CalibrationRun {
        var feedDelay: Double
        /// The audio relay's delay, before its own latency.
        var relayDelay: Double
        var scene: SceneEffect?
        var microphone: MicrophoneEffect
    }

    /// The scenario's last run, for the recording that follows it: the feed's and the relay's delays, and what it saved.
    struct Calibrated {
        var run: CalibrationRun
        var pictureDelay: Double
        var audioInputDelay: Double
        /// Why the run's microphone was not judged (the VM's audio shifted, the relay's delay varied, the marks before
        /// it not heard alike): the values it saved may carry that, or have no truth, so the recording's audio is not
        /// judged on them either; nil when judged.
        var microphoneSkipped: String?
    }

    struct CalibrationOutcome {
        var failures: [String] = []
        var details: [String] = []
        var calibrated: Calibrated?
    }

    /// The scenario's runs, each into `home`'s calibration file, deleted before.
    func calibrationRuns(_ scenario: Scenario, _ calibrates: Scenario.Calibrates, home: URL, logs: URL,
                         draws: inout SeededDraws) throws -> CalibrationOutcome {
        func drawnRun(scene: SceneEffect.Kind?, microphone: MicrophoneEffect.Kind, recorded: Bool = false) -> CalibrationRun {
            CalibrationRun(feedDelay: draws.rounded(in: recorded ? EndToEndValues.recordedFeedDelays : EndToEndValues.feedDelays),
                           relayDelay: draws.rounded(in: recorded ? EndToEndValues.recordedRelayDelays : EndToEndValues.relayDelays),
                           scene: scene.map { SceneEffect.draw($0, using: &draws) },
                           microphone: MicrophoneEffect.draw(microphone, using: &draws))
        }
        // The first run, number `Scenario.Calibrates.cleanRunNumber`, is the clean one.
        var runs = [drawnRun(scene: nil, microphone: .clean)]
        switch calibrates {
        case .thenRecords:
            runs.append(drawnRun(scene: nil, microphone: .clean, recorded: true))
        case .fuzz(let count):
            // Each run the next kind from a drawn start, so runs of different seeds cover every kind.
            let scenes = SceneEffect.Kind.allCases, microphones = MicrophoneEffect.Kind.allCases
            let sceneStart = Int(draws.next() % UInt64(scenes.count)), microphoneStart = Int(draws.next() % UInt64(microphones.count))
            for index in 0..<count {
                runs.append(drawnRun(scene: scenes[(sceneStart + index) % scenes.count],
                                     microphone: microphones[(microphoneStart + index) % microphones.count]))
            }
        }

        var outcome = CalibrationOutcome()
        var tally = CalibrationTally()
        var recorded = RecordedCalibration()
        var cameraRuns = JudgedCount(.cameraRuns), microphoneRuns = JudgedCount(.microphoneRuns)
        var extraRuns = 0
        var number = -1
        while number + 1 < runs.count {
            number += 1
            let run = runs[number]
            try interruption.check()
            let label = "run \(number)"
            var seen: [Double] = [], screenshots = "", load = "", flashFeedFrames: [Int] = [], stamps: [Double] = [], relaySlips = (count: 0, largest: 0.0)
            let skipsBefore = microphoneRuns.skips.count
            var skipReason: RigSkip?
            var tapOffset: Double?, tapOffsetAfter: Double?, relaySounds: (onsets: [Double], copies: [Double]) = ([], [])
            let calibration = try calibrateOnce(run, number: number, scenario: scenario, home: home, logs: logs, seen: &seen,
                                                screenshots: &screenshots, load: &load, flashFeedFrames: &flashFeedFrames, stamps: &stamps, relaySlips: &relaySlips,
                                                tapOffset: &tapOffset, tapOffsetAfter: &tapOffsetAfter, relaySounds: &relaySounds)
            outcome.details.append("calibration \(label): the VM's load while msr calibrate ran: \(load)")
            outcome.details.append("calibration \(label): the test camera's feed captured \(screenshots), saw flashes at "
                                   + seen.map(Self.clock).joined(separator: ", "))
            let relayDelay = run.relayDelay
            let sceneName = run.scene?.kind.rawValue ?? "clean"
            let pictures = try pictureDelays(logs.appending(path: "calibration-\(number)"), flashFeedFrames: flashFeedFrames,
                                             stamps: stamps, seen: seen)
            outcome.details.append(String(format: "calibration %@: the feed delay %.3f s; picture against picture: %@, the camera file's own flashes %@, its first frames showing them %@; the feed frames' stamps against the screen file %@, the screen file's lag behind the feed's screenshots %@",
                                          label, run.feedDelay, Self.seconds(pictures.truth), Self.seconds(pictures.direct),
                                          Self.seconds(pictures.firstShowing), Self.seconds(pictures.stamped), Self.seconds(pictures.lag)))
            // Bounds no recorder code shares: the camera file's first frames showing the flashes where the feed stamped
            // them, and the screen file near the feed's own screenshots.
            if let firstShowing = pictures.firstShowing, let stamped = pictures.stamped, abs(firstShowing - stamped) > EndToEndValues.cameraCalibrationTolerance {
                outcome.failures.append(String(format: "calibration %@: the camera file's flashes lie %+.1f ms from where the feed stamped them",
                                               label, (firstShowing - stamped) * 1000))
            }
            if let failure = pictures.screenFailure {
                outcome.failures.append("calibration \(label): the screen file: \(failure)")
            }
            if run.scene == nil, let truth = pictures.truth, let direct = pictures.direct,
               abs(truth - direct) > EndToEndValues.cameraCalibrationTolerance / 2 {
                outcome.failures.append(String(format: "calibration %@: the rig's truth %.4f s and the camera file's own flashes %.4f s disagree",
                                               label, truth, direct))
            }
            var camera: CalibrationJudge.Judged?
            if let pictureTruth = pictures.truth {
                let judged = CalibrationJudge.camera(calibration, uniqueID: TestCameraProtocol.camera.uniqueID, truth: pictureTruth)
                camera = judged
                cameraRuns.judge()
                tally.add("camera \(sceneName)", judged.verdict)
                outcome.details.append(String(format: "calibration %@: truth %.4f s plus half a feed frame, scene %@: %@ %@", label, pictureTruth,
                                              run.scene?.description ?? "clean", Self.measured(judged.measured), judged.verdict.rawValue))
                if judged.verdict == .wrong || (judged.verdict == .refused && calibrates.failsOnRefusal(runNumber: number)) {
                    outcome.failures.append(String(format: "calibration %@ (scene %@): the test camera's picture delay %@, truth %.4f s plus half a feed frame",
                                                   label, sceneName, Self.measured(judged.measured), pictureTruth))
                }
            } else {
                // A failure, never a skip: it may be the recorder's file.
                outcome.failures.append("calibration \(label): no picture delay truth: \(pictures.why ?? "too few flashes marked in the camera file match the screen file's")")
            }

            outcome.details.append(String(format: "calibration %@: the audio relay's time stamps slipped %d times, up to %.1f ms",
                                          label, relaySlips.count, relaySlips.largest * 1000))
            // The truth by the relay's own time stamps, per sound heard during the run (`RelayDelay`).
            let relayMeasured = RelayDelay.measure(onsets: relaySounds.onsets, copies: relaySounds.copies)
            let microphone = CalibrationJudge.microphone(calibration, uid: Machine.loopbackUID, truth: (relayMeasured.delay ?? 0) + (tapOffset ?? 0))
            let evidence = MicrophoneRunEvidence.of(tapOffsetMeasured: tapOffset != nil, copiedAnySound: !relaySounds.copies.isEmpty,
                                                    relayDelayMeasured: relayMeasured.delay != nil)
            if evidence == .judged, let tapOffset, let measuredRelay = relayMeasured.delay {
                let truth = measuredRelay + tapOffset
                let shift = try audioShift(logs.appending(path: "calibration-\(number)"), err: logs.appending(path: "calibration-\(number).err"),
                                           tapOffset: tapOffset)
                let rigMoved = AudioShift.rigMoved(slipLargest: relaySlips.largest, tapOffset: tapOffset, tapOffsetAfter: tapOffsetAfter)
                if let shift, rigMoved {
                    outcome.details.append(String(format: "calibration %@: the rig's: the VM's audio shifted mid-run (a tone by %+.1f ms, the relay's stamps or the tap offset moved too), so the audio input delay (%@) is not judged",
                                                  label, shift * 1000, Self.measured(microphone.measured)))
                    skipReason = .audioShifted
                    microphoneRuns.skip(String(format: "%@: the VM's audio shifted (a tone by %+.1f ms)", label, shift * 1000))
                } else {
                    microphoneRuns.judge()
                    tally.add("audio input \(run.microphone.kind.rawValue)", microphone.verdict)
                    if let shift {
                        outcome.details.append(String(format: "calibration %@: a tone of the system audio file shifted by %+.1f ms, though neither the relay's stamps nor the tap offset moved: the recorder's, so judged", label, shift * 1000))
                    }
                    let after = tapOffsetAfter.map { String(format: "%+.1f ms", $0 * 1000) } ?? "not heard alike"
                    outcome.details.append(String(format: "calibration %@: audio relay %.3f s, by its time stamps %.4f s over %d sounds (%.1f ms apart), its tap %+.1f ms (after the run %@), %@, truth %.4f s: %@ %@",
                                                  label, relayDelay, measuredRelay, relaySounds.copies.count, relayMeasured.spread * 1000, tapOffset * 1000, after,
                                                  run.microphone.description, truth, Self.measured(microphone.measured), microphone.verdict.rawValue))
                    if microphone.verdict == .wrong || (microphone.verdict == .refused && calibrates.failsOnRefusal(runNumber: number)) {
                        // The tap's offset can move, the recorder's system audio with it (61 ms, seen 2026-12-04); it also moves at the run's end.
                        let moved = AudioShift.tapOffsetMoved(tapOffset, after: tapOffsetAfter)
                        outcome.failures.append(String(format: "calibration %@ (%@): the audio input delay of %@ %@, truth %.4f s%@", label,
                                                       run.microphone.kind.rawValue, Machine.loopbackName, Self.measured(microphone.measured), truth,
                                                       moved ? "; the tap offset moved or went unheard by the run's end (\(after)): maybe the rig's" : ""))
                    }
                }
            } else if evidence == .copiedNoSound {
                outcome.failures.append("calibration \(label): the audio relay copied no sound, so no microphone is judged; the VM's tap may be deaf or `msr calibrate` may have played no calibration tone")
            } else if evidence == .skipped(.marksUnheard) {
                // The rig's own evidence: the rig alone plays and hears the marks, before `msr calibrate` starts.
                outcome.details.append("calibration \(label): the rig's: the audio relay's tap did not hear its marks alike (marks-\(number).out), so no microphone is judged")
                skipReason = .marksUnheard
                microphoneRuns.skip("\(label): the relay's tap did not hear its marks alike")
            } else if evidence == .skipped(.relayDelayVaried) {
                let why = String(format: "the relay's delay varied %.1f ms between its %d sounds", relayMeasured.spread * 1000, relaySounds.copies.count)
                let each = zip(relaySounds.copies, relaySounds.onsets).map { String(format: "%.3f %.4f", $1, $0 - $1) }
                outcome.details.append("calibration \(label): the rig's: \(why), so the audio input delay (\(Self.measured(microphone.measured))) is not judged; each sound's onset (host seconds) and delay: \(each.joined(separator: ", "))")
                skipReason = .relayDelayVaried
                microphoneRuns.skip("\(label): \(why)")
            } else {
                throw DriverError("calibration \(label): the microphone's evidence \(evidence) has no check (`MicrophoneRunEvidence.of`)")
            }
            if calibrates == .thenRecords {
                recorded.ran(pictureDelay: camera?.measured, audioInputDelay: microphone.measured)
                let skipped = microphoneRuns.skips.count > skipsBefore ? microphoneRuns.skips.last : nil
                outcome.calibrated = recorded.last.map {
                    Calibrated(run: run, pictureDelay: $0.pictureDelay, audioInputDelay: $0.audioInputDelay, microphoneSkipped: skipped)
                }
                if number == runs.count - 1, calibrates.wantsAnExtraRun(lastMicrophoneSkip: skipReason, extraRuns: extraRuns, failed: !outcome.failures.isEmpty) {
                    extraRuns += 1
                    runs.append(drawnRun(scene: nil, microphone: .clean, recorded: true))
                    outcome.details.append("calibration \(label): the microphone was not judged on the rig's evidence (\(skipped!)), so extra run \(extraRuns) of \(EndToEndValues.extraCalibrationRuns) is made before the recording")
                }
            }
        }
        if case .fuzz = calibrates { outcome.details += tally.lines.map { "calibration-fuzz \($0)" } }
        for count in [cameraRuns, microphoneRuns] {
            outcome.details.append("judged: \(count.line)")
            if let failure = count.failure(least: EndToEndValues.leastJudged(count.kind, runs: runs.count, records: calibrates == .thenRecords)) {
                outcome.failures.append(failure)
            }
        }
        if calibrates == .thenRecords, outcome.calibrated == nil, outcome.failures.isEmpty {
            outcome.failures.append("calibration: the last run saved no picture delay or no audio input delay, so there is nothing to record with")
        }
        return outcome
    }

    /// A time of day, "23:34:35.533".
    static func clock(_ seconds: Double) -> String {
        String(format: "%02d:%02d:%06.3f", Int(seconds / 3600), Int(seconds / 60) % 60, seconds.truncatingRemainder(dividingBy: 60))
    }

    private static let keptPrefix = "The calibration run's recording is kept at "

    private static func measured(_ value: Double?) -> String { value.map { String(format: "saved %.4f s", $0) } ?? "none saved" }

    private static func seconds(_ value: Double?) -> String { value.map { String(format: "%.4f s", $0) } ?? "none" }

    /// The test camera's picture delay in the run's kept recording, picture against picture: `truth` from the frames
    /// whose frame counter is a feed frame the feed marked as first showing a flash, `direct` from the camera file's own
    /// brightness (a scene effect may change it); each less the screen file's flashes. `firstShowing` from the first frames showing
    /// those feed frames (the truth in a recording without capture times), `stamped` from the feed frames' own stamps
    /// instead, and `lag` the screen file's flashes against those the feed saw (`seen`, `stamps`: times of day).
    private func pictureDelays(_ kept: URL, flashFeedFrames: [Int], stamps: [Double], seen: [Double]) throws
        -> (truth: Double?, firstShowing: Double?, direct: Double?, stamped: Double?, lag: Double?, screenFailure: String?, placements: [Double], why: String?) {
        guard let folder = try FileManager.default.contentsOfDirectory(at: kept, includingPropertiesForKeys: nil).first else {
            return (nil, nil, nil, nil, nil, nil, [], "no recording kept in \(kept.path)")
        }
        return try pictureDelays(in: folder, flashFeedFrames: flashFeedFrames, stamps: stamps, seen: seen)
    }

    /// `pictureDelays` of the recording in `folder`.
    private func pictureDelays(in folder: URL, flashFeedFrames: [Int], stamps: [Double], seen: [Double]) throws
        -> (truth: Double?, firstShowing: Double?, direct: Double?, stamped: Double?, lag: Double?, screenFailure: String?, placements: [Double], why: String?) {
        let recording = try JSONValue(json: Data(contentsOf: folder.appending(path: "recording.json")))
        guard let files = recording["files"]?.array, let started = recording["started"]?.string.flatMap({ try? Date($0, strategy: .iso8601) }) else {
            return (nil, nil, nil, nil, nil, nil, [], "no files or no start in \(folder.path)/recording.json")
        }
        let startedAt = started.timeIntervalSince(Calendar.current.startOfDay(for: started))
        typealias VideoFile = (url: URL, start: Double, size: [Int], captureTimes: [Double]?)
        func file(_ key: String) -> VideoFile? {
            guard let entry = files.first(where: { $0[key] != nil && ($0["cameraUniqueID"]?.string ?? TestCameraProtocol.camera.uniqueID) == TestCameraProtocol.camera.uniqueID }),
                  let name = entry["name"]?.string, let start = entry["start"]?.number,
                  let size = entry["frameSize"]?.array?.compactMap(\.number).map(Int.init), size.count == 2 else { return nil }
            return (folder.appending(path: name), start, size, entry["frameCaptureTimes"]?.array?.compactMap(\.number))
        }
        guard let screen = file("screen"), let camera = file("camera") else { return (nil, nil, nil, nil, nil, nil, [], "no screen file or no camera file") }
        /// Each frame's time on the recording's ticks, and, in a calibration run, its capture time.
        func frames(_ file: VideoFile, crop: PixelRect, samples: Int) throws -> (strips: [[UInt8]], times: [Double], captured: [Double]?) {
            let strips = try media.strip(file.url, crop: crop, samples: samples)
            let inFile = try media.frameTimes(file.url)
            guard strips.count == inFile.count else { throw DriverError("\(file.url.lastPathComponent): \(strips.count) frames decoded, \(inFile.count) timed") }
            var captured: [Double]?
            if let kept = file.captureTimes {
                guard let times = PictureDelayTruth.captureTimes(ofFrameTimes: inFile, kept: kept) else {
                    throw DriverError("\(file.url.lastPathComponent): \(inFile.count) frames, \(kept.count) capture times in recording.json")
                }
                captured = times
            }
            return (strips, inFile.map { file.start + $0 }, captured)
        }
        // A calibration run's truths and bounds are on capture times, as calibration measures since 2026-12-05: a frame's
        // wait for its tick is no part of a picture delay. The per-flash placements stay on the ticks: they judge the
        // camera file as recorded.
        let screenFrames = try frames(screen, crop: PixelRect(x: 0, y: 0, width: screen.size[0], height: screen.size[1]), samples: 1)
        let screenBrightness = screenFrames.strips.map { Double($0[0]) / 255 }
        let screenFlashes = FlashOnsets.onsets(brightness: screenBrightness, times: screenFrames.captured ?? screenFrames.times)
        // A still screen's held first frame keeps its older capture time: the span the file covers stays on the ticks.
        let screenSpan = (screenFrames.times.first ?? 0)...(screenFrames.times.last ?? 0)
        let place = CameraPicture.place(holding: .landscape, frame: ScreenSize(width: camera.size[0], height: camera.size[1]))
        let counted = try frames(camera, crop: FrameCounter.strip(in: place), samples: FrameCounter.bits)
        let counters = counted.strips.map(FrameCounter.read)
        let firstShowing = PictureDelayTruth.frameTimes(ofFeedFrames: flashFeedFrames, counters: counters, times: counted.captured ?? counted.times)
        let marked = counted.captured.map { PictureDelayTruth.betweenFrameTimes(ofFeedFrames: flashFeedFrames, counters: counters, times: $0) }
            ?? firstShowing
        let whole = try frames(camera, crop: PixelRect(x: 0, y: 0, width: camera.size[0], height: camera.size[1]), samples: 1)
        let wholeBrightness = whole.strips.map { Double($0[0]) / 255 }
        let ownFlashes = whole.captured.map { FlashOnsets.betweenFrames(brightness: wholeBrightness, times: $0) }
            ?? FlashOnsets.onsets(brightness: wholeBrightness, times: whole.times)
        return (PictureDelayTruth.delay(cameraFlashes: marked, screenFlashes: screenFlashes),
                PictureDelayTruth.delay(cameraFlashes: firstShowing, screenFlashes: screenFlashes),
                PictureDelayTruth.delay(cameraFlashes: ownFlashes, screenFlashes: screenFlashes),
                PictureDelayTruth.delay(cameraFlashes: stamps.map { $0 - startedAt }, screenFlashes: screenFlashes),
                PictureDelayTruth.screenFileLag(screenFlashes: screenFlashes, seen: seen.map { $0 - startedAt }, within: screenSpan),
                PictureDelayTruth.screenFileFailure(screenFlashes: screenFlashes, seen: seen.map { $0 - startedAt }, within: screenSpan),
                PictureDelayTruth.placements(ofFeedFrames: flashFeedFrames, stamps: stamps.map { $0 - startedAt },
                                             counters: counters, times: counted.times), nil)
    }

    /// One `msr --debug calibrate --unattended` with the feed and the relay as `run` says, its throwaway folder moved
    /// into the logs: the calibration file it saved, nil when none.
    private func calibrateOnce(_ run: CalibrationRun, number: Int, scenario: Scenario, home: URL, logs: URL,
                               seen: inout [Double], screenshots: inout String, load: inout String, flashFeedFrames: inout [Int], stamps: inout [Double],
                               relaySlips: inout (count: Int, largest: Double), tapOffset: inout Double?, tapOffsetAfter: inout Double?,
                               relaySounds: inout (onsets: [Double], copies: [Double])) throws -> JSONValue? {
        let file = home.appending(path: "Library/Application Support/Multi Screen Recorder/calibration.json")
        try? FileManager.default.removeItem(at: file)
        let feed = try TestCameraFeed(feedDelay: run.feedDelay, holding: .landscape, effect: run.scene)
        feed.start()
        defer { feed.stop() }
        defer { seen = feed.flashesSeen; screenshots = ScreenshotPace.rate(times: feed.screenshotTimes, feedFramesWithoutNew: feed.feedFramesWithoutNew, feedFrames: feed.feedFramesShowing); flashFeedFrames = feed.flashFeedFrames; stamps = feed.flashFeedFrameStamps }
        let relay = try AudioRelay(delay: run.relayDelay, effect: run.microphone, seed: seed &+ UInt64(number))
        defer { relay.stop() }
        try relay.start()
        tapOffset = try relayTapOffset(relay, logs: logs, name: "marks-\(number)")
        let soundsBefore = relay.onsets.count
        // Only the run's own slips, as the recording's: not those while the marks play.
        relay.resetSlips()

        var environment = ProcessInfo.processInfo.environment
        environment["HOME"] = home.path
        let process = try ChildProcess(
            executable: msr.path, arguments: ["--debug", "calibrate", "--unattended"] + scenario.flags, environment: environment,
            standardOutput: logs.appending(path: "calibration-\(number).out"), standardError: logs.appending(path: "calibration-\(number).err"))
        try restorer.started(process, stopSignal: SIGINT)
        defer { try? restorer.ended(process) }
        let loadWatch = try LoadWatch()
        defer { load = loadWatch.stop() }
        guard process.wait(seconds: EndToEndValues.calibrationRunLimit, interrupted: { interruption.happened }) else {
            process.signal(SIGINT)
            if !process.wait(seconds: 30) { process.signal(SIGKILL) }
            try interruption.check()
            throw DriverError("msr calibrate (run \(number)) did not end within \(Int(EndToEndValues.calibrationRunLimit)) s")
        }
        guard process.exit == .exited(0) else {
            throw DriverError("msr calibrate (run \(number)) ended with \(process.exit.map { "\($0)" } ?? "no status"): \(process.errors())")
        }
        let sounds = relay.onsets[soundsBefore...]
        relaySlips = relay.slips
        tapOffsetAfter = try relayTapOffset(relay, logs: logs, name: "marks-\(number)-after")
        relaySounds = (Array(sounds), Array(relay.copies.dropFirst(soundsBefore).prefix(sounds.count)))
        // msr --debug keeps the run's recording in the temporary folder: into the logs with the rest.
        if let line = process.errors().split(separator: "\n").last(where: { $0.hasPrefix(Self.keptPrefix) }) {
            try FileManager.default.moveItem(at: URL(filePath: String(line.dropFirst(Self.keptPrefix.count))),
                                             to: logs.appending(path: "calibration-\(number)"))
        }
        let calibration = FileManager.default.fileExists(atPath: file.path) ? try JSONValue(json: Data(contentsOf: file)) : nil
        return calibration
    }

    /// Before a calibration scenario, why the VM's audio is too busy for it (`HostBusy.audio`), after
    /// `probeTries` probes of the relay's slips; nil when quiet or the scenario has no audio to judge.
    func audioBusy(before scenario: Scenario) throws -> String? {
        guard scenario.calibrates != nil else { return nil }
        var slips = 0
        for attempt in 1...EndToEndValues.probeTries {
            let relay = try AudioRelay(delay: 0, effect: .clean, seed: seed)
            try relay.start()
            try interruption.sleep(until: Date().addingTimeInterval(EndToEndValues.probeSeconds))
            slips = relay.slips.count
            relay.stop()
            if !HostBusy.audio(slips: slips) { return nil }
            if attempt < EndToEndValues.probeTries { try interruption.sleep(until: Date().addingTimeInterval(EndToEndValues.probeRetryWait)) }
        }
        return String(format: "the VM's audio relay slipped %d times in %.0f s, more than %d, in each of %d probes",
                      slips, EndToEndValues.probeSeconds, EndToEndValues.probeSlipLimit, EndToEndValues.probeTries)
    }

    /// How much later the relay's tap stamps what it hears than the default output plays it, from the marks the
    /// `marks` helper plays (`TapOffset`); nil when it did not hear them alike.
    func relayTapOffset(_ relay: AudioRelay, logs: URL, name: String) throws -> Double? {
        let marks = try ChildProcess(executable: ownExecutable, arguments: ["marks"], environment: ProcessInfo.processInfo.environment,
                                     standardOutput: logs.appending(path: "\(name).out"), standardError: logs.appending(path: "\(name).err"))
        try restorer.started(marks, stopSignal: SIGTERM)
        defer { try? restorer.ended(marks) }
        guard marks.wait(seconds: 10, interrupted: { interruption.happened }) else {
            marks.signal(SIGKILL)
            try interruption.check()
            throw DriverError("the relay's marks did not end within 10 s")
        }
        guard marks.exit == .exited(0) else { throw DriverError("the relay's marks ended with \(marks.exit.map { "\($0)" } ?? "no status"): \(marks.errors())") }
        return TapOffset.measure(played: marks.output().split(separator: "\n").compactMap { Double($0) }, heard: relay.onsets)
    }

    /// The largest shift beyond half a frame of a calibration tone in the run's system audio file against its aimed
    /// time (from `msr --debug`'s detail lines) plus the tap offset (`AudioShift`); nil when none moved.
    private func audioShift(_ kept: URL, err: URL, tapOffset: Double) throws -> Double? {
        guard let folder = try FileManager.default.contentsOfDirectory(at: kept, includingPropertiesForKeys: nil).first,
              let files = try JSONValue(json: Data(contentsOf: folder.appending(path: "recording.json")))["files"]?.array,
              let entry = files.first(where: { $0["audioSource"]?.string == "System audio" }),
              let name = entry["name"]?.string, let start = entry["start"]?.number else { return nil }
        let aimed = try String(contentsOf: err, encoding: .utf8).split(separator: "\n").compactMap { line -> Double? in
            guard line.hasPrefix("\(name): tone at "), let match = line.firstMatch(of: /tone at ([0-9.]+) s/) else { return nil }
            return Double(match.1)
        }
        let url = folder.appending(path: name)
        guard let stream = try media.probe(url).audio.first else { return nil }
        let rate = stream.sampleRate ?? 48_000
        let onsets = AudioShift.onsets(samples: try media.samples(url, stream: stream.index, sampleRate: rate), sampleRate: Double(rate),
                                       startsAt: stream.firstSampleTime(fileStartsAt: start))
        return AudioShift.shifted(AudioShift.shifts(aimed: aimed, onsets: onsets, tapOffset: tapOffset, from: stream.firstSampleTime(fileStartsAt: start)))
    }

    /// On full calibration, every flash's feed frame in the test camera's file lies within half a frame of where the
    /// feed stamped it less the picture delay, the screen file's flashes near the feed's screenshots (the camera against
    /// the screen only reported), the clicks in the loopback device's file and the system audio's, less its tap offset
    /// and its saved delay, within half a frame, each file placed by its timecode, and each click in the loopback
    /// device's file, placed by `started` and its `start`, within half a frame of when the flash helper played it
    /// (`PlayedClicks`); the camera's and the loopback device's files carry the values the calibration saved. Lip sync
    /// (`LipSync`) is reported, not judged. Which of the click line-up and the played clicks the rig's evidence skips,
    /// and the fault that fails the click line-up first (a missing audio file, a system audio file without audio, the
    /// flash helper's missing output), is `RecordingRigSkip`'s.
    func lineUpFailures(_ files: [ListedFile], started: Double?, folder: URL, logs: URL, calibrated: Calibrated, feed: TestCameraFeed?) throws -> [String] {
        var failures: [String] = []
        func timeOfDay(_ file: ListedFile) -> Double? { TimecodeValue(file.timecode)?.seconds }
        func flashes(_ file: ListedFile, frameSize: [Int]) throws -> [Double] {
            let url = folder.appending(path: file.name)
            guard let start = timeOfDay(file), frameSize.count == 2 else { return [] }
            let brightness = try media.strip(url, crop: PixelRect(x: 0, y: 0, width: frameSize[0], height: frameSize[1]), samples: 1)
                .map { Double($0[0]) / 255 }
            let times = try media.frameTimes(url).map { start + $0 }
            guard brightness.count == times.count else { throw DriverError("\(file.name): \(brightness.count) frames decoded, \(times.count) timed") }
            return FlashOnsets.onsets(brightness: brightness, times: times)
        }
        func lineUp(_ what: String, _ reference: [Double], _ other: [Double], within tolerance: Double) {
            let offsets = SignalAnalysis.clickOffsets(reference, other)
            if offsets.count < max(reference.count - 1, EndToEndValues.lineUpLeast) {
                failures.append("\(what): \(offsets.count) of \(reference.count) found")
            } else if let worst = offsets.max(by: { abs($0) < abs($1) }), abs(worst) > tolerance {
                failures.append(String(format: "%@: one is %.1f ms off, more than %.1f ms", what, worst * 1000, tolerance * 1000))
            }
        }

        var screenFlashes: [Double] = [], cameraFlashes: [Double] = [], loopbackClicks: [Double] = []
        // Why the played clicks are not judged, if so; `RecordingRigSkip` decides on every path.
        let playedClicksSkip: String?
        var clickLineUp = JudgedCount(.clickLineUp), playedClicks = JudgedCount(.playedClicks)
        var skippedByTheRecording = false
        let helper = FlashHelperOutput(text: (try? String(contentsOf: logs.appending(path: "flash.out"), encoding: .utf8)) ?? "")
        let screen = files.first { if case .screen = $0.source { true } else { false } }
        let camera = files.first { if case .camera(TestCameraProtocol.camera.uniqueID, _, _, _) = $0.source { true } else { false } }
        if let screen, case .screen(_, _, let screenSize, _) = screen.source, let camera, case .camera(_, _, let cameraSize, _) = camera.source {
            if camera.calibration != "full" || camera.delay != calibrated.pictureDelay {
                failures.append("\(camera.name): calibration \(camera.calibration ?? "-") with \(camera.delay.map { "\($0)" } ?? "no") picture delay, expected full with \(calibrated.pictureDelay)")
            }
            screenFlashes = try flashes(screen, frameSize: screenSize)
            cameraFlashes = try flashes(camera, frameSize: cameraSize)
            // Information only: the screen file's lag moves by up to a frame from flash to flash, on the owner's Mac
            // as in the VM, so each file is judged against the truth below, never against the other.
            let againstScreen = SignalAnalysis.clickOffsets(screenFlashes, cameraFlashes).sorted()
            details.append("the flashes of \(camera.name) against \(screen.name): \(againstScreen.count) of \(screenFlashes.count) found"
                           + (againstScreen.isEmpty ? "" : String(format: ", median %+.1f ms, from %+.1f to %+.1f ms", againstScreen[againstScreen.count / 2] * 1000,
                                                                   againstScreen[0] * 1000, againstScreen[againstScreen.count - 1] * 1000)))
            // Bounds no recorder code shares, the camera file moved by its picture delay: each flash's feed frame where
            // the feed stamped it less that delay, the screen file near the feed's own screenshots.
            if let feed {
                let pictures = try pictureDelays(in: folder, flashFeedFrames: feed.flashFeedFrames, stamps: feed.flashFeedFrameStamps,
                                                 seen: feed.flashesSeen)
                let placed = pictures.placements.map { String(format: "%+.1f", ($0 + calibrated.pictureDelay) * 1000) }
                details.append(String(format: "the recording's camera against its screen: picture against picture %@, the feed frames' stamps less the picture delay %@, the screen file's lag behind the feed's screenshots %@; each flash's feed frame in the camera file less its stamp and the picture delay, ms: %@%@",
                                      Self.seconds(pictures.truth), Self.seconds(pictures.stamped.map { $0 - calibrated.pictureDelay }),
                                      Self.seconds(pictures.lag), placed.joined(separator: ", "), pictures.why.map { " (\($0))" } ?? ""))
                let why = pictures.why.map { " (\($0))" } ?? ""
                if let failure = PictureDelayTruth.placementFailure(pictures.placements, pictureDelay: calibrated.pictureDelay) {
                    failures.append("\(camera.name): \(failure)\(why)")
                }
                if let failure = pictures.screenFailure {
                    failures.append("\(screen.name): \(failure)")
                }
            } else {
                failures.append("\(camera.name): no feed of the test camera to judge its flashes against")
            }
        } else {
            failures.append("the recording has no screen file or no file of \(TestCameraProtocol.camera.name) to line up")
        }

        let loopback = files.first { if case .audioInput(Machine.loopbackUID, _, _) = $0.source { true } else { false } }
        let system = files.first { $0.source == .systemAudio }
        func track(_ file: ListedFile, startsAt start: Double?) throws -> ToneCheck.Track? {
            let url = folder.appending(path: file.name)
            let probe = try media.probe(url)
            guard let start, let stream = probe.audio.first else { return nil }
            let rate = stream.sampleRate ?? 48_000
            return ToneCheck.Track(name: file.name, samples: try media.samples(url, stream: stream.index, sampleRate: rate),
                                   sampleRate: Double(rate), startsAt: stream.firstSampleTime(fileStartsAt: start))
        }
        if let loopback { loopbackClicks = try track(loopback, startsAt: timeOfDay(loopback)).map(clickStarts) ?? [] }
        if let loopback, let system {
            if loopback.calibration != "full" || loopback.delay != calibrated.audioInputDelay {
                failures.append("\(loopback.name): calibration \(loopback.calibration ?? "-") with \(loopback.delay.map { "\($0)" } ?? "no") audio input delay, expected full with \(calibrated.audioInputDelay)")
            }
            let originals = try systemOriginals(track(system, startsAt: timeOfDay(system)), helper: helper)
            var heard: (clicks: [Double], tapOffset: Double)?, moved: String?, rigMoved = false
            if case .heard(let clicks, let tapOffset, let shift) = originals {
                heard = (clicks, tapOffset)
                moved = shift.map { String(format: "a click of %@ moved by %+.1f ms from the others", system.name, $0 * 1000) }
                rigMoved = recordingRelay.map {
                    AudioShift.rigMoved(slipLargest: $0.slipLargest, tapOffset: tapOffset, tapOffsetAfter: $0.tapOffsetAfter)
                } ?? false
            }
            var fault: String?
            if case .unknown(let why) = originals { fault = why }
            let skip = RecordingRigSkip.decide(fault: fault, lastRunSkipped: calibrated.microphoneSkipped, relaySpread: recordingRelay?.spread,
                                                 marksHeard: heard != nil, movedClick: moved, rigMoved: rigMoved)
            playedClicksSkip = skip.playedClicks
            skippedByTheRecording = skip.byTheRecording
            if let failure = skip.failure {
                failures.append("the clicks of \(loopback.name) against \(system.name): \(failure)")
            } else if let why = skip.clickLineUp {
                clickLineUp.skip(why)
                details.append("the clicks of \(loopback.name) against \(system.name): the rig's: \(why), not judged")
            } else if let heard {
                if let moved {
                    details.append("the clicks of \(loopback.name): \(moved), but neither the relay's stamps nor the tap offset moved: it may be the recorder's, so judged")
                }
                // The system audio stamps a click its tap offset after it played, and its file moves it by the delay
                // saved against the screen files (none when not saved); the loopback device's file, on the delay saved
                // against the tones' aimed times, places it where it played (calibration.md, "Two references"). Both by
                // the values saved, so within the loopback's own tolerance: fault-free recordings lay 1.0 to 1.1 ms off
                // (2026-12-04); a system audio delay of -12.9 ms applied the wrong way round, 26.6 ms.
                let late = heard.tapOffset - (system.delay ?? 0)
                lineUp("the clicks of \(loopback.name) against \(system.name) less its tap offset and delay (\(String(format: "%+.1f ms", late * 1000)))",
                       heard.clicks.map { $0 - late }, loopbackClicks, within: EndToEndValues.microphoneCalibrationTolerance)
                clickLineUp.judge()
            }
        } else {
            let missing = "the recording has no file of \(Machine.loopbackName) or no system audio file to line up"
            failures.append(missing)
            playedClicksSkip = RecordingRigSkip.decide(fault: missing, lastRunSkipped: calibrated.microphoneSkipped, relaySpread: recordingRelay?.spread,
                                                       marksHeard: false, movedClick: nil, rigMoved: false).playedClicks
        }
        if let loopback {
            let what = "the clicks of \(loopback.name) against when the flash helper played them"
            if let why = playedClicksSkip {
                playedClicks.skip(why)
                details.append("\(what): the rig's: \(why), not judged")
            } else if let started, let toneStart = helper.toneStart.map(timeOfDay(hostTime:)) {
                // Placed by `started` and its `start`, not the timecode, which rounds the start to a frame.
                let heard = try track(loopback, startsAt: started + loopback.start).map(clickStarts) ?? []
                let offsets = heard.map { ($0 - toneStart - ($0 - toneStart).rounded()) * 1000 }
                details.append("\(what), ms: " + offsets.map { String(format: "%+.1f", $0) }.joined(separator: ", "))
                playedClicks.judge()
                if let failure = PlayedClicks.failure(heard: heard, toneStart: toneStart) { failures.append("\(what): \(failure)") }
            } else {
                failures.append("\(what): no readable started in recording.json, or the flash helper told no tone start (flash.out)")
            }
        }
        reportLipSync(helper: helper, cameraFlashes: cameraFlashes, loopbackClicks: loopbackClicks, screenFlashes: screenFlashes, feed: feed)
        // The too-few-judged failures alone, when the recording's own evidence skipped the checks, may get an extra
        // recording (`recordingRigSkipped`).
        var tooFew: [String] = []
        for count in [clickLineUp, playedClicks] {
            details.append("judged: \(count.line)")
            if let failure = count.failure(least: EndToEndValues.leastJudged(count.kind, runs: 2, records: true)) { tooFew.append(failure) }
        }
        recordingRigSkipped = skippedByTheRecording ? tooFew : nil
        return failures + tooFew
    }

    enum SystemClicks {
        /// The clicks, the tap offset, and how far a click moved apart from the others beyond `AudioShift.limit`, if any.
        case heard([Double], tapOffset: Double, shift: Double?)
        /// The relay's tap did not hear the marks before the recording alike: no tap offset to place the clicks by.
        case marksUnheard
        case unknown(String)
    }

    /// The clicks the system audio file carries of those the flash helper played, without the relay's copies the
    /// system audio carries too (the default output is the loopback device): each played click's first within
    /// `AudioShift`'s reach of its place, from click starts 0.15 s apart: a copy that comes sooner is part of its
    /// click and leaves its start, a later one is a click of its own the original comes before.
    func systemOriginals(_ system: ToneCheck.Track?, helper: FlashHelperOutput) -> SystemClicks {
        guard let system else { return .unknown("no audio in the system audio file") }
        guard let played = playedClickTimes(helper) else {
            return .unknown("the flash helper told no tone start or no flash's time (flash.out)")
        }
        guard let tapOffset = calibratedTapOffset else { return .marksUnheard }
        let clicks = clickStarts(system)
        return .heard(AudioShift.heard(aimed: played, onsets: clicks, tapOffset: tapOffset, from: system.startsAt), tapOffset: tapOffset,
                      shift: AudioShift.movedApart(AudioShift.shifts(aimed: played, onsets: clicks, tapOffset: tapOffset, from: system.startsAt)))
    }

    /// A track's click starts as times of day.
    func clickStarts(_ track: ToneCheck.Track) -> [Double] {
        SignalAnalysis.clickStarts(track.samples, sampleRate: track.sampleRate, gap: 0.15).map { track.startsAt + $0 }
    }

    /// A host time as the time of day the recording's timecodes count.
    func timeOfDay(hostTime: Double) -> Double {
        let now = Date(), host = Double(AudioConvertHostTimeToNanos(AudioGetCurrentHostTime())) / 1e9
        return now.addingTimeInterval(hostTime - host).timeIntervalSince(Calendar.current.startOfDay(for: now))
    }

    /// When the flash helper played each click of its tone up to its last flash, as times of day: every second from
    /// its tone's start, the last flash's own click included; nil when it told neither.
    func playedClickTimes(_ helper: FlashHelperOutput) -> [Double]? {
        guard let toneStart = helper.toneStart, let last = helper.flashes.max() else { return nil }
        return (0...Int((last - toneStart).rounded())).map { timeOfDay(hostTime: toneStart + Double($0)) }
    }

    /// Lip sync of `lineUpFailures`, reported, not judged: the recording's offset, the physical one and their
    /// difference go into the run log, on times of day.
    private func reportLipSync(helper: FlashHelperOutput, cameraFlashes: [Double], loopbackClicks: [Double], screenFlashes: [Double],
                               feed: TestCameraFeed?) {
        let what = "lip sync of \(TestCameraProtocol.camera.name) and \(Machine.loopbackName), reported, not judged"
        guard let toneStart = helper.toneStart, !helper.flashes.isEmpty else {
            details.append("\(what): the flash helper told no tone start or no flash's time (flash.out)")
            return
        }
        let presented = helper.flashes.map { timeOfDay(hostTime: $0) }
        let againstScreen = SignalAnalysis.clickOffsets(presented, screenFlashes).sorted()
        details.append("lip sync: each flash's time from " + helper.sources.joined(separator: ", ")
                       + "; the screen file's flashes less those: " + againstScreen.map { String(format: "%+.1f", $0 * 1000) }.joined(separator: ", ") + " ms")
        // The light as the test camera's input saw it: the feed's first screenshot showing each flash.
        let seen = feed?.flashesSeenHostTimes.filter { $0 >= toneStart } ?? []
        let recording = SignalAnalysis.clickOffsets(loopbackClicks, cameraFlashes).sorted()
        guard !recording.isEmpty, let physical = LipSync.physicalOffset(seen: seen, toneStart: toneStart) else {
            details.append("\(what): no flash of the camera's file lies near a click of the loopback device's, or the feed saw no flash")
            return
        }
        let offset = recording[recording.count / 2]
        let planned = LipSync.physicalOffset(seen: helper.flashes, toneStart: toneStart)
        details.append(String(format: "%@: the recording's offset %+.1f ms (camera flash less loopback click, median of %d), the physical %+.1f ms (the feed's first sight less played, %d flashes; the display link's planned time less played %@), the difference %+.1f ms",
                              what, offset * 1000, recording.count, physical * 1000, seen.count,
                              planned.map { String(format: "%+.1f ms", $0 * 1000) } ?? "none", (offset - physical) * 1000))
    }
}
