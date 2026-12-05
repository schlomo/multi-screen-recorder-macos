import Foundation
import RecorderLogic

/// A calibration run's result (D94): the values kept, and a row per recorded camera, audio input and the system audio.
public struct CalibrationOutcome: Sendable {
    public var calibration: Calibration
    /// The cameras', then the system audio's, then the audio inputs', as the start window lists them.
    public var rows: [CalibrationResultRow]
    /// What went wrong reading the files, one line each, told beside the table.
    public var errors: [String]

    /// What was looked for and found per source, one line each, for `--debug`.
    public var details: [String]

    public init(calibration: Calibration, rows: [CalibrationResultRow], errors: [String] = [], details: [String] = []) {
        self.calibration = calibration
        self.rows = rows
        self.errors = errors
        self.details = details
    }
}

public enum CalibrationMeasurement {
    /// Each recorded camera's picture delay against the screen files' flashes, each audio input's audio input delay
    /// against the calibration tones' aimed times (seconds on the recording's shared clock), each from its first file
    /// still recording at `from`, and the system audio delay against the screen files' flashes; the files are read from `from`, the countdown's start, on,
    /// so the wait before it costs no time. `formats` are the camera files' formats, by file name; `cameras` the
    /// cameras the run was recording and `audioSources` the audio sources it was recording, each of which gets a row,
    /// also when it has no file.
    @concurrent public static func measure(
        folder: URL, manifest: RecordingManifest, cameras: [CameraTracker.Source], audioSources: [AudioTracker.Source],
        flashes: [Double], tones: [Double], from: Double, formats: [String: CameraFormat], day: String
    ) async -> CalibrationOutcome {
        var outcome = CalibrationOutcome(calibration: Calibration(), rows: [])
        func number(_ file: String) -> Int { SourceLabel.listPosition(ofFileName: file).number }
        func isRecording(_ end: Double?) -> Bool { (end ?? .infinity) > from }
        let audioFiles = manifest.audioFiles.filter { isRecording($0.end) }
        let screenFiles = manifest.files.filter { isRecording($0.end) }
        let cameraFiles = manifest.cameraFiles.filter { isRecording($0.end) }
        let systemAudioFile = audioFiles.first { $0.audioSourceUID == nil }
        // The screen files' flashes on their capture times, the reference of the cameras' and the system audio's delays:
        // read once. On ticks only for the comparison in `--debug`.
        var screens: [[Double]] = []
        var screensOnTicks: [[Double]] = []
        var screenDetails: [String] = []
        var screenFileIsUnreadable = false
        if !cameraFiles.isEmpty || systemAudioFile != nil {
            for screen in screenFiles {
                do {
                    let (times, regions) = try await CalibrationReader.brightness(
                        of: folder.appending(path: screen.name), from: max(0, from - screen.start))
                    let lumas = CalibrationAnalysis.wholePicture(regions)
                    let details = CalibrationAnalysis.flashDetails(
                        times: try captureTimes(of: times, in: screen), lumas: lumas, aimed: flashes, needed: CalibrationAnalysis.screenFlashRiseNeeded)
                    screens.append(details.compactMap(\.found))
                    screensOnTicks.append(CalibrationAnalysis.flashDetails(
                        times: times.map { $0 + screen.start }, lumas: lumas, aimed: flashes, needed: CalibrationAnalysis.screenFlashRiseNeeded
                    ).compactMap(\.found))
                    screenDetails += details.map { "\(screen.name): \($0.text)" }
                } catch {
                    outcome.errors.append("\(screen.name) could not be read: \(ErrorDetail(error).text)")
                    screenFileIsUnreadable = true
                }
            }
        }
        let screenFlashes = CalibrationAnalysis.screenFlashes(screens, aimed: flashes)
        // Both stop a camera before its own refusals: its flashes are measured against the screens'.
        let tooFewScreenFlashes = screenFlashes.count < CalibrationAnalysis.signalsNeeded
        let screensApart = CalibrationAnalysis.screensApart(screens, aimed: flashes)
        let screensAreApart = screensApart > CalibrationAnalysis.oneFrameAtMost * CalibrationAnalysis.frameDuration
        if screens.count > 1 { screenDetails.append(String(format: "the screen files show the flashes %.3f s apart", screensApart)) }
        var seen = Set<String>()
        for file in cameraFiles where seen.insert(file.cameraUniqueID).inserted {
            let source = SourceCell.camera(number(file.name), name: file.camera)
            guard let format = formats[file.name] else {
                outcome.errors.append("\(file.name): its format is not known")
                outcome.rows.append(CalibrationResultRow(source: source, result: .noPictureRecorded))
                continue
            }
            let times: [Double]
            let regions: [[Double]]
            let captured: [Double]
            do {
                (times, regions) = try await CalibrationReader.brightness(of: folder.appending(path: file.name), from: max(0, from - file.start))
                captured = try captureTimes(of: times, in: file)
            } catch {
                outcome.errors.append("\(file.name) could not be read: \(ErrorDetail(error).text)")
                outcome.rows.append(CalibrationResultRow(source: source, result: .noPictureRecorded))
                continue
            }
            let (signal, refusal, why) = CalibrationAnalysis.flashSignal(times: captured, regions: regions, aimed: flashes)
            if refusal != nil { outcome.details.append("\(file.name): \(why)") }
            let chosen = signal ?? refusal?.chosen
            let agreement = chosen?.agreement(times: captured, aimed: flashes, screenFlashes: screenFlashes)
            if let chosen {
                outcome.details.append(String(
                    format: "%@: brightness of %@, from %.2f to %.2f, a flash needs %.3f (quiet %.3f)", file.name, chosen.followingText,
                    chosen.lumas.min() ?? 0, chosen.lumas.max() ?? 0, chosen.needed, chosen.quiet))
                let details = CalibrationAnalysis.flashDetails(times: captured, lumas: chosen.lumas, aimed: flashes, needed: chosen.needed)
                outcome.details += details.map { "\(file.name): \($0.text)" }
                let flashesFound = details.compactMap { $0.rise?.halfway }
                outcome.details += screenFlashes.map { shown in
                    let found = CalibrationAnalysis.delay(of: flashesFound, after: shown).map { String(format: "found at %.3f s (%+.3f s)", shown + $0, $0) }
                    return String(format: "%@: the screens' flash at %.3f s: %@", file.name, shown, found ?? "not found")
                }
                outcome.details.append("\(file.name): halfway up on capture times, \(spreadText(of: flashesFound, after: screenFlashes))")
                let onTicks = CalibrationAnalysis.flashDetails(
                    times: times.map { $0 + file.start }, lumas: chosen.lumas, aimed: flashes, needed: chosen.needed).compactMap(\.found)
                let shownOnTicks = CalibrationAnalysis.screenFlashes(screensOnTicks, aimed: flashes)
                outcome.details.append("\(file.name): for comparison, on ticks, \(spreadText(of: onTicks, after: shownOnTicks))")
            }
            var row = if screenFiles.isEmpty {
                CalibrationResultRow(source: source, result: .noScreenRecorded)
            } else if screenFileIsUnreadable {
                CalibrationResultRow(source: source, result: .screenFileUnreadable)
            } else if tooFewScreenFlashes {
                CalibrationResultRow(source: source, result: .tooFewScreenFlashes)
            } else if screensAreApart {
                CalibrationResultRow(source: source, result: .screensApart)
            } else if let refusal {
                CalibrationResultRow(source: source, refusal: refusal.kind, agreement: agreement, signals: flashes.count)
            } else {
                CalibrationResultRow(source: source, agreement: agreement, signals: flashes.count, range: Calibration.pictureDelays)
            }
            if !format.deliversTheTickRate { row.slowFramesPerSecond = format.maxFramesPerSecond }
            if let delay = row.keptDelay {
                outcome.calibration.cameras.append(Calibration.Camera(
                    uniqueID: file.cameraUniqueID, name: file.camera, format: format.description, pictureDelay: delay, measured: day))
            }
            outcome.rows.append(row)
        }
        for camera in cameras where camera.state != .notRecorded && !seen.contains(camera.uniqueID) {
            guard let number = camera.number else { continue }
            outcome.errors.append("\(camera.name): no file was recorded")
            outcome.rows.append(CalibrationResultRow(source: .camera(number, name: camera.name), result: .noPictureRecorded))
        }
        outcome.rows.sort { ($0.source.number ?? .max) < ($1.source.number ?? .max) }
        let recorded = audioSources.filter { $0.state != .notRecorded }
        if recorded.contains(where: { $0.id == .systemAudio }), !audioFiles.contains(where: { $0.audioSourceUID == nil }) {
            outcome.errors.append("System audio: no file was recorded")
            outcome.rows.append(CalibrationResultRow(source: .systemAudio(isRecorded: true), result: .noSoundCame))
        }
        if let file = systemAudioFile {
            let source = SourceCell.systemAudio(isRecorded: true)
            if screenFiles.isEmpty {
                outcome.rows.append(CalibrationResultRow(source: source, result: .noScreenRecorded))
            } else if tones.isEmpty {
                outcome.rows.append(CalibrationResultRow(source: source, result: .noTonePlayed))
            } else {
                let heard = await heard(file, in: folder, from: from, aimed: tones, outcome: &outcome)
                if heard == nil {
                    outcome.rows.append(CalibrationResultRow(source: source, result: .noSoundRecorded))
                } else if screenFileIsUnreadable {
                    outcome.rows.append(CalibrationResultRow(source: source, result: .screenFileUnreadable))
                } else if tooFewScreenFlashes {
                    outcome.rows.append(CalibrationResultRow(source: source, result: .tooFewScreenFlashes))
                } else {
                    let row = CalibrationResultRow(
                        source: source,
                        agreement: CalibrationAnalysis.delay(
                            of: heard?.compactMap(\.found) ?? [],
                            aimed: screenFlashes, within: CalibrationAnalysis.agreementOfFrameTimes),
                        signals: tones.count, range: Calibration.systemAudioDelays)
                    if let delay = row.keptDelay { outcome.calibration.systemAudio = Calibration.SystemAudio(delay: delay, measured: day) }
                    outcome.rows.append(row)
                }
            }
        }
        var inputRows: [CalibrationResultRow] = []
        var heardNothing: [Calibration.Microphone] = []
        for file in audioFiles {
            guard let uid = file.audioSourceUID, seen.insert(uid).inserted else { continue }
            let source = SourceCell.audioInput(number(file.name), name: file.audioSource)
            guard !tones.isEmpty else {
                inputRows.append(CalibrationResultRow(source: source, result: .noTonePlayed))
                continue
            }
            guard let heard = await heard(file, in: folder, from: from, aimed: tones, outcome: &outcome)?.compactMap(\.found) else {
                inputRows.append(CalibrationResultRow(source: source, result: .noSoundRecorded))
                continue
            }
            let row = CalibrationResultRow(
                source: source, agreement: CalibrationAnalysis.delay(of: heard, aimed: tones, within: CalibrationAnalysis.agreementOfSampleTimes),
                signals: tones.count, range: Calibration.audioInputDelays)
            if let delay = row.keptDelay {
                outcome.calibration.microphones.append(Calibration.Microphone(
                    uid: uid, name: file.audioSource, audioInputDelay: delay, measured: day))
            } else if row.result == .noSignal {
                heardNothing.append(.notMeasurable(uid: uid, name: file.audioSource, measured: day))
            }
            inputRows.append(row)
        }
        // Only a run that proved the tones audible, by another input calibrated, may call an input not measurable.
        if !outcome.calibration.microphones.isEmpty { outcome.calibration.microphones += heardNothing }
        for source in recorded {
            guard case .input(let uid) = source.id, !seen.contains(uid) else { continue }
            outcome.errors.append("\(source.name): no file was recorded")
            inputRows.append(CalibrationResultRow(source: .audioInput(source.number, name: source.name), result: .noSoundCame))
        }
        outcome.rows += inputRows.sorted { ($0.source.number ?? .max) < ($1.source.number ?? .max) }
        outcome.details += screenDetails
        return outcome
    }

    /// Where the calibration tones start in an audio file read from `from` on, on the shared clock, each with its match;
    /// A file's frame times read (seconds from its first frame) as their capture times: a calibration run's files keep them.
    private static func captureTimes(of times: [Double], in file: some VideoFileEntry) throws -> [Double] {
        guard let kept = file.frameCaptureTimes, let captured = CalibrationAnalysis.captureTimes(of: times, frameCaptureTimes: kept) else {
            throw CalibrationMeasurementError("its frames' capture times are missing from the recording manifest")
        }
        return captured
    }

    /// The median of each flash's delay after the screens', and their range.
    private static func spreadText(of found: [Double], after shown: [Double]) -> String {
        let delays = shown.compactMap { CalibrationAnalysis.delay(of: found, after: $0) }.sorted()
        guard let lowest = delays.first, let highest = delays.last else { return "no flash found after the screens'" }
        return String(format: "the delay is %.4f s, the median of %d flashes, from %.4f to %.4f s", delays[delays.count / 2], delays.count, lowest, highest)
    }

    /// nil, with the error told, when the file cannot be read. The lines for `--debug` go to the outcome.
    @concurrent private static func heard(
        _ file: RecordingManifest.AudioFile, in folder: URL, from: Double, aimed tones: [Double], outcome: inout CalibrationOutcome
    ) async -> [CalibrationAnalysis.SignalDetail]? {
        do {
            let (samples, sampleRate, firstSample) = try await CalibrationReader.sound(
                of: folder.appending(path: file.name), from: max(0, from - file.start))
            let details = CalibrationAnalysis.toneDetails(
                samples: samples, firstSample: firstSample, start: file.start, sampleRate: sampleRate, aimed: tones)
            outcome.details += details.map { "\(file.name): \($0.text)" }
            return details
        } catch {
            outcome.errors.append("\(file.name) could not be read: \(ErrorDetail(error).text)")
            return nil
        }
    }
}

struct CalibrationMeasurementError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
