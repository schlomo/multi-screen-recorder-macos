import Foundation
import RecorderLogic

/// A calibration run's result (D94): the values kept, and a row per recorded camera, audio input and the system audio.
public struct CalibrationOutcome: Sendable {
    public var calibration: Calibration
    /// The cameras', then the system audio's, then the audio inputs', as the start window lists them.
    public var rows: [CalibrationResultRow]
    /// What went wrong reading the files, one line each, told beside the table.
    public var errors: [String]

    public init(calibration: Calibration, rows: [CalibrationResultRow], errors: [String] = []) {
        self.calibration = calibration
        self.rows = rows
        self.errors = errors
    }

    public var everyCameraMeasured: Bool { rows.filter { $0.source.kind == .camera }.allSatisfy { $0.keptDelay != nil } }
}

public enum CalibrationMeasurement {
    /// Each recorded camera's picture delay and each audio input's audio input delay, from its first file, against
    /// the flashes and calibration tones (seconds on the recording's shared clock), and the system audio delay against
    /// the screen files' flashes; `formats` are the camera files' formats, by file name; `cameras` the cameras the run
    /// was recording, each of which gets a row, also when it has no file.
    public static func measure(
        folder: URL, manifest: RecordingManifest, cameras: [CameraTracker.Source], flashes: [Double], tones: [Double], formats: [String: CameraFormat], day: String
    ) async throws -> CalibrationOutcome {
        var outcome = CalibrationOutcome(calibration: Calibration(), rows: [])
        func number(_ file: String) -> Int { SourceLabel.listPosition(ofFileName: file).number }
        var seen = Set<String>()
        for file in manifest.cameraFiles where seen.insert(file.cameraUniqueID).inserted {
            let source = SourceCell.camera(number(file.name), name: file.camera)
            guard let format = formats[file.name] else {
                outcome.errors.append("\(file.name): its format is not known")
                outcome.rows.append(CalibrationResultRow(source: source, result: .noPictureRecorded))
                continue
            }
            let times: [Double]
            let lumas: [Double]
            do {
                (times, lumas) = try await CalibrationReader.brightness(of: folder.appending(path: file.name))
            } catch {
                outcome.errors.append("\(file.name) could not be read: \(ErrorDetail(error).text)")
                outcome.rows.append(CalibrationResultRow(source: source, result: .noPictureRecorded))
                continue
            }
            let found = CalibrationAnalysis.flashes(times: times.map { $0 + file.start }, lumas: lumas)
            let row = CalibrationResultRow(
                source: source, agreement: CalibrationAnalysis.delay(of: found, aimed: flashes), signals: flashes.count,
                range: Calibration.pictureDelays)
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
        if let file = manifest.audioFiles.first(where: { $0.audioSourceUID == nil }) {
            let source = SourceCell.systemAudio(isRecorded: true)
            if manifest.files.isEmpty {
                outcome.rows.append(CalibrationResultRow(source: source, result: .noScreenRecorded))
            } else if tones.isEmpty {
                outcome.rows.append(CalibrationResultRow(source: source, result: .noTonePlayed))
            } else {
                let heard = await heard(file, in: folder, aimed: tones, errors: &outcome.errors)
                var screens: [[Double]] = []
                var isUnreadable = false
                for screen in manifest.files {
                    do {
                        let (times, lumas) = try await CalibrationReader.brightness(of: folder.appending(path: screen.name))
                        screens.append(CalibrationAnalysis.flashes(times: times.map { $0 + screen.start }, lumas: lumas))
                    } catch {
                        outcome.errors.append("\(screen.name) could not be read: \(ErrorDetail(error).text)")
                        isUnreadable = true
                    }
                }
                if heard == nil {
                    outcome.rows.append(CalibrationResultRow(source: source, result: .noSoundRecorded))
                } else if isUnreadable {
                    outcome.rows.append(CalibrationResultRow(source: source, result: .screenFileUnreadable))
                } else {
                    let row = CalibrationResultRow(
                        source: source,
                        agreement: CalibrationAnalysis.delay(
                            of: heard ?? [],
                            aimed: CalibrationAnalysis.screenFlashes(screens, aimed: flashes)),
                        signals: tones.count, range: Calibration.systemAudioDelays)
                    if let delay = row.keptDelay { outcome.calibration.systemAudio = Calibration.SystemAudio(delay: delay, measured: day) }
                    outcome.rows.append(row)
                }
            }
        }
        for file in manifest.audioFiles {
            guard let uid = file.audioSourceUID, seen.insert(uid).inserted else { continue }
            let source = SourceCell.audioInput(number(file.name), name: file.audioSource)
            guard !tones.isEmpty else {
                outcome.rows.append(CalibrationResultRow(source: source, result: .noTonePlayed))
                continue
            }
            guard let heard = await heard(file, in: folder, aimed: tones, errors: &outcome.errors) else {
                outcome.rows.append(CalibrationResultRow(source: source, result: .noSoundRecorded))
                continue
            }
            let row = CalibrationResultRow(
                source: source, agreement: CalibrationAnalysis.delay(of: heard, aimed: tones),
                signals: tones.count, range: Calibration.audioInputDelays)
            if let delay = row.keptDelay {
                outcome.calibration.microphones.append(Calibration.Microphone(
                    uid: uid, name: file.audioSource, audioInputDelay: delay, measured: day))
            }
            outcome.rows.append(row)
        }
        return outcome
    }

    /// Where the calibration tones start in an audio file, on the shared clock; nil, with the error told, when the
    /// file cannot be read.
    private static func heard(
        _ file: RecordingManifest.AudioFile, in folder: URL, aimed tones: [Double], errors: inout [String]
    ) async -> [Double]? {
        do {
            let (samples, sampleRate) = try await CalibrationReader.sound(of: folder.appending(path: file.name))
            return CalibrationAnalysis.tones(samples: samples, start: file.start, sampleRate: sampleRate, aimed: tones)
        } catch {
            errors.append("\(file.name) could not be read: \(ErrorDetail(error).text)")
            return nil
        }
    }
}
