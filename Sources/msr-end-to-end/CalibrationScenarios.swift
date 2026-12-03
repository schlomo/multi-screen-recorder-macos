import EndToEndLogic
import Foundation

/// The calibration scenarios' runs of `msr calibrate` (docs/design/end-to-end-tests.md, "The calibration scenarios"):
/// the test camera fed at a drawn picture delay, the audio relay playing into the loopback device at a drawn delay,
/// each saved value judged against the truth. The picture delay's truth is the feed's own; the audio input delay's is
/// the reference run's value moved by the difference of the relay's delays, as only the recorder knows when it aimed
/// its tones (the recording on full calibration checks the absolute line-up).
extension Driver {
    struct CalibrationRun {
        var pictureDelay: Double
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
    }

    struct CalibrationOutcome {
        var failures: [String] = []
        var details: [String] = []
        var calibrated: Calibrated?
    }

    /// The reference run and the scenario's further runs, each into `home`'s calibration file, deleted before.
    func calibrationRuns(_ scenario: Scenario, _ calibrates: Scenario.Calibrates, home: URL, logs: URL,
                         draws: inout SeededDraws) throws -> CalibrationOutcome {
        func drawnRun(scene: SceneEffect.Kind?, microphone: MicrophoneEffect.Kind) -> CalibrationRun {
            CalibrationRun(pictureDelay: draws.rounded(in: EndToEndValues.pictureDelays),
                           relayDelay: draws.rounded(in: EndToEndValues.relayDelays),
                           scene: scene.map { SceneEffect.draw($0, using: &draws) },
                           microphone: MicrophoneEffect.draw(microphone, using: &draws))
        }
        var runs = [drawnRun(scene: nil, microphone: .clean)]
        switch calibrates {
        case .thenRecords:
            runs.append(drawnRun(scene: nil, microphone: .clean))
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
        var reference: (relayDelay: Double, measured: Double)?
        for (number, run) in runs.enumerated() {
            try interruption.check()
            let label = number == 0 ? "reference run" : "run \(number)"
            var seen: [Double] = [], captures = 0
            let calibration = try calibrateOnce(run, number: number, scenario: scenario, home: home, logs: logs, seen: &seen, captures: &captures)
            outcome.details.append("calibration \(label): the test camera's feed captured \(captures) screen frames, saw flashes at "
                                   + seen.map(Self.clock).joined(separator: ", "))
            let relayDelay = run.relayDelay
            let sceneName = run.scene?.kind.rawValue ?? "clean"
            let camera = CalibrationJudge.camera(calibration, uniqueID: TestCameraProtocol.camera.uniqueID, truth: run.pictureDelay)
            tally.add("camera \(sceneName)", camera.verdict)
            outcome.details.append(String(format: "calibration %@: picture delay %.3f s, scene %@: %@ %@", label, run.pictureDelay,
                                          run.scene?.description ?? "clean", Self.measured(camera.measured), camera.verdict.rawValue))
            if camera.verdict == .wrong || (calibrates == .thenRecords && camera.verdict == .refused) {
                outcome.failures.append(String(format: "calibration %@ (scene %@): the test camera's picture delay %@, truth %.3f s",
                                               label, sceneName, Self.measured(camera.measured), run.pictureDelay))
            }

            let heard = (calibration?["microphones"]?.array?.first { $0["uid"]?.string == Machine.loopbackUID }?["audioInputDelay"]?.number)
            if number == 0 {
                if let heard {
                    reference = (relayDelay, heard)
                    outcome.details.append(String(format: "calibration reference run: audio relay %.3f s, %@: audio input delay %.4f s, the reference",
                                                  relayDelay, run.microphone.description, heard))
                } else {
                    outcome.failures.append("calibration reference run: no audio input delay saved for \(Machine.loopbackName) from the clean audio relay, so no microphone is judged")
                }
                continue
            }
            guard let ref = reference else { continue }
            let truth = ref.measured + relayDelay - ref.relayDelay
            let microphone = CalibrationJudge.microphone(calibration, uid: Machine.loopbackUID, truth: truth)
            tally.add("audio input \(run.microphone.kind.rawValue)", microphone.verdict)
            outcome.details.append(String(format: "calibration %@: audio relay %.3f s, %@, truth %.4f s: %@ %@", label, relayDelay,
                                          run.microphone.description, truth, Self.measured(microphone.measured), microphone.verdict.rawValue))
            if microphone.verdict == .wrong || (calibrates == .thenRecords && microphone.verdict == .refused) {
                outcome.failures.append(String(format: "calibration %@ (%@): the audio input delay of %@ %@, truth %.4f s", label,
                                               run.microphone.kind.rawValue, Machine.loopbackName, Self.measured(microphone.measured), truth))
            }
            if calibrates == .thenRecords, let pictureDelay = camera.measured, let audioInputDelay = microphone.measured {
                outcome.calibrated = Calibrated(run: run, pictureDelay: pictureDelay, audioInputDelay: audioInputDelay)
            }
        }
        if case .fuzz = calibrates { outcome.details += tally.lines.map { "calibration-fuzz \($0)" } }
        return outcome
    }

    /// A time of day, "23:34:35.533".
    static func clock(_ seconds: Double) -> String {
        String(format: "%02d:%02d:%06.3f", Int(seconds / 3600), Int(seconds / 60) % 60, seconds.truncatingRemainder(dividingBy: 60))
    }

    private static let keptPrefix = "The calibration run's recording is kept at "

    private static func measured(_ value: Double?) -> String { value.map { String(format: "saved %.4f s", $0) } ?? "none saved" }

    /// One `msr --debug calibrate --unattended` with the feed and the relay as `run` says, its throwaway folder moved
    /// into the logs: the calibration file it saved, nil when none.
    private func calibrateOnce(_ run: CalibrationRun, number: Int, scenario: Scenario, home: URL, logs: URL,
                               seen: inout [Double], captures: inout Int) throws -> JSONValue? {
        let file = home.appending(path: "Library/Application Support/Multi Screen Recorder/calibration.json")
        try? FileManager.default.removeItem(at: file)
        let feed = try TestCameraFeed(pictureDelay: run.pictureDelay, holding: .landscape, effect: run.scene)
        feed.start()
        defer { feed.stop() }
        defer { seen = feed.flashesSeen; captures = feed.captures }
        let relay = try AudioRelay(delay: run.relayDelay, effect: run.microphone, seed: seed &+ UInt64(number))
        defer { relay.stop() }
        try relay.start()

        var environment = ProcessInfo.processInfo.environment
        environment["HOME"] = home.path
        let process = try ChildProcess(
            executable: msr.path, arguments: ["--debug", "calibrate", "--unattended"] + scenario.flags, environment: environment,
            standardOutput: logs.appending(path: "calibration-\(number).out"), standardError: logs.appending(path: "calibration-\(number).err"))
        try restorer.started(process, stopSignal: SIGINT)
        defer { try? restorer.ended(process) }
        guard process.wait(seconds: EndToEndValues.calibrationRunLimit, interrupted: { interruption.happened }) else {
            process.signal(SIGINT)
            if !process.wait(seconds: 30) { process.signal(SIGKILL) }
            try interruption.check()
            throw DriverError("msr calibrate (run \(number)) did not end within \(Int(EndToEndValues.calibrationRunLimit)) s")
        }
        guard process.exit == .exited(0) else {
            throw DriverError("msr calibrate (run \(number)) ended with \(process.exit.map { "\($0)" } ?? "no status"): \(process.errors())")
        }
        // msr --debug keeps the run's recording in the temporary folder: into the logs with the rest.
        if let line = process.errors().split(separator: "\n").last(where: { $0.hasPrefix(Self.keptPrefix) }) {
            try FileManager.default.moveItem(at: URL(filePath: String(line.dropFirst(Self.keptPrefix.count))),
                                             to: logs.appending(path: "calibration-\(number)"))
        }
        let calibration = FileManager.default.fileExists(atPath: file.path) ? try JSONValue(json: Data(contentsOf: file)) : nil
        return calibration
    }

    /// On full calibration, the flashes in the screen's file and the test camera's lie on the same tick within one
    /// frame, and the clicks in the loopback device's file and the system audio's within half a frame, each file
    /// placed by its timecode; the camera's and the loopback device's files carry the values the calibration saved.
    func lineUpFailures(_ files: [ListedFile], folder: URL, calibrated: Calibrated) throws -> [String] {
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

        let screen = files.first { if case .screen = $0.source { true } else { false } }
        let camera = files.first { if case .camera(TestCameraProtocol.camera.uniqueID, _, _, _) = $0.source { true } else { false } }
        if let screen, case .screen(_, _, let screenSize, _) = screen.source, let camera, case .camera(_, _, let cameraSize, _) = camera.source {
            if camera.calibration != "full" || camera.delay != calibrated.pictureDelay {
                failures.append("\(camera.name): calibration \(camera.calibration ?? "-") with \(camera.delay.map { "\($0)" } ?? "no") picture delay, expected full with \(calibrated.pictureDelay)")
            }
            lineUp("the flashes of \(camera.name) against \(screen.name)", try flashes(screen, frameSize: screenSize),
                   try flashes(camera, frameSize: cameraSize), within: EndToEndValues.cameraCalibrationTolerance)
        } else {
            failures.append("the recording has no screen file or no file of \(TestCameraProtocol.camera.name) to line up")
        }

        let loopback = files.first { if case .audioInput(Machine.loopbackUID, _, _) = $0.source { true } else { false } }
        let system = files.first { $0.source == .systemAudio }
        if let loopback, let system {
            if loopback.calibration != "full" || loopback.delay != calibrated.audioInputDelay {
                failures.append("\(loopback.name): calibration \(loopback.calibration ?? "-") with \(loopback.delay.map { "\($0)" } ?? "no") audio input delay, expected full with \(calibrated.audioInputDelay)")
            }
            func clicks(_ file: ListedFile) throws -> [Double] {
                let url = folder.appending(path: file.name)
                let probe = try media.probe(url)
                guard let start = timeOfDay(file), let stream = probe.audio.first else { return [] }
                let rate = stream.sampleRate ?? 48_000
                return ToneCheck.Track(name: file.name, samples: try media.samples(url, stream: stream.index, sampleRate: rate),
                                       sampleRate: Double(rate), startsAt: stream.firstSampleTime(fileStartsAt: start)).clicks
            }
            lineUp("the clicks of \(loopback.name) against \(system.name)", try clicks(system), try clicks(loopback),
                   within: EndToEndValues.microphoneCalibrationTolerance)
        } else {
            failures.append("the recording has no file of \(Machine.loopbackName) or no system audio file to line up")
        }
        return failures
    }
}
