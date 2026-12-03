import AVFoundation
import Foundation
import Testing
@testable import RecorderCore
@testable import RecorderLogic

extension GlobalRecordingLog {
    /// A calibration run's files are read from the countdown on (D94): the preview before it, however long, is not read,
    /// and what is measured is the same as from the whole file. Nested here as the video writer writes detail lines.
    @Suite struct CalibrationReaderTests {
        private let folder = FileManager.default.temporaryDirectory.appending(path: "calibration-reader-\(UUID().uuidString)", directoryHint: .isDirectory)
        private static let flashes = (0..<10).map { 4.0 + 0.4 * Double($0) }
        private static let frameSize = FrameSize(width: 320, height: 180)
        /// The camera file starts 1.5 s into the recording, at tick 45.
        private static let cameraFirstTick: Int64 = 45
        private static let cameraFile = "t Camera 1 - Osmo.mov"
        private static let microphoneFile = "t Audio 1 - Razer.mov"
        private static let systemAudioFile = "t Audio 0 - System.mov"
        private static let screenFile = "t Screen 1 - LG.mov"

        /// A frame of `luma`, its top left 40 by 40 pixels, 4 of the 144 regions, at `corner` when given.
        private func frame(luma: UInt8, corner: UInt8? = nil) throws -> CVPixelBuffer {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(
                nil, Self.frameSize.width, Self.frameSize.height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
            let picture = try #require(buffer)
            CVPixelBufferLockBaseAddress(picture, [])
            for plane in 0..<CVPixelBufferGetPlaneCount(picture) {
                let bytes = CVPixelBufferGetBytesPerRowOfPlane(picture, plane) * CVPixelBufferGetHeightOfPlane(picture, plane)
                memset(CVPixelBufferGetBaseAddressOfPlane(picture, plane)!, Int32(plane == 0 ? luma : 128), bytes)
            }
            if let corner {
                let row = CVPixelBufferGetBytesPerRowOfPlane(picture, 0)
                for line in 0..<40 { memset(CVPixelBufferGetBaseAddressOfPlane(picture, 0)! + line * row, Int32(corner), 40) }
            }
            CVPixelBufferUnlockBaseAddress(picture, [])
            return picture
        }

        /// A camera file up to 9 s into the recording: dark, white for 3 frames from 0.1 s after each flash.
        /// With `onlyInTheCorner`, only the top left 40 by 40 pixels turn white.
        private func writeCameraFile(flashes: [Double] = flashes, onlyInTheCorner: Bool = false) async throws {
            try await writeVideoFile(
                Self.cameraFile, source: .camera(uniqueID: "C1", number: 1, name: "Osmo"), firstTick: Self.cameraFirstTick, litAfter: 0.09,
                flashes: flashes, lit: onlyInTheCorner ? try frame(luma: 40, corner: 220) : nil)
        }

        /// A screen file from the recording's start up to 9 s: white for 3 frames from each flash on.
        private func writeScreenFile() async throws {
            try await writeVideoFile(Self.screenFile, source: .screen(uuid: "S1", number: 1, name: "LG"), firstTick: 0, litAfter: 0)
        }

        private func writeVideoFile(_ name: String, source: VideoFileMetadata.Source, firstTick: Int64, litAfter: Double, flashes: [Double] = flashes, lit: CVPixelBuffer? = nil) async throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let writer = try VideoFileWriter(
                url: folder.appending(path: name), frameSize: Self.frameSize, firstTick: firstTick,
                timecode: Timecode(start: Date(), timeZone: .current),
                metadata: VideoFileMetadata(
                    source: source, frameSize: Self.frameSize, recordingStarted: "2026-12-03T10:00:00.000+01:00", app: "tests"))
            let dark = try frame(luma: 40), white = try lit ?? frame(luma: 220)
            let lastTick: Int64 = 270
            for tick in firstTick...lastTick {
                let time = TickGrid.recording.seconds(ofTick: tick)
                let lit = flashes.contains { time >= $0 + litAfter && time < $0 + litAfter + 0.1 }
                while try !writer.append(lit ? white : dark, tick: tick) { try await Task.sleep(for: .milliseconds(1)) }
            }
            try await writer.finish(lastTick: lastTick)
        }

        /// A microphone file of 10 s from the recording's start, with the calibration tone 0.2 s after each flash.
        private func writeMicrophoneFile() async throws {
            try await writeAudioFile(Self.microphoneFile, toneAfter: 0.2)
        }

        /// The system audio's file of 10 s from the recording's start, with the calibration tone 0.12 s after each flash.
        private func writeSystemAudioFile() async throws {
            try await writeAudioFile(Self.systemAudioFile, toneAfter: 0.12)
        }

        private func writeAudioFile(_ name: String, toneAfter: Double) async throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let description = AudioFileDescription(source: .systemAudio, recordingStarted: "2026-12-03T10:00:00.000+01:00", app: "tests")
            let writer = try AudioFileWriter(
                url: folder.appending(path: name), description: description, firstTick: 0,
                timecode: Timecode(start: Date(), timeZone: .current))
            let rate = RecorderValues.audioSampleRate
            var samples = [Float](repeating: 0, count: 10 * rate)
            for time in Self.flashes.map({ $0 + toneAfter }) {
                for (index, sample) in CalibrationAnalysis.tone(sampleRate: Double(rate)).enumerated() { samples[Int(time * Double(rate)) + index] = sample }
            }
            while try !writer.append([samples, samples], at: 0) { try await Task.sleep(for: .milliseconds(1)) }
            try await writer.finish(endPosition: Int64(samples.count))
        }

        private var manifest: RecordingManifest {
            var manifest = RecordingManifest(app: "x", started: Date(), timeZone: .current, settings: .defaults)
            manifest.files.append(.init(
                name: Self.screenFile, screen: "LG", screenUUID: "S1", frameSize: Self.frameSize, start: 0, timecode: "00:00:00:00"))
            manifest.cameraFiles.append(.init(
                name: Self.cameraFile, camera: "Osmo", cameraUniqueID: "C1", frameSize: Self.frameSize,
                start: TickGrid.recording.seconds(ofTick: Self.cameraFirstTick), timecode: "00:00:01:15"))
            manifest.audioFiles.append(.init(
                name: Self.systemAudioFile, audioSource: "System", audioSourceUID: nil, channels: .stereo, start: 0, timecode: "00:00:00:00"))
            manifest.audioFiles.append(.init(
                name: Self.microphoneFile, audioSource: "Razer", audioSourceUID: "R", channels: .mono(1), start: 0, timecode: "00:00:00:00"))
            return manifest
        }

        private func measure(_ manifest: RecordingManifest, from: Double, flashes: [Double] = flashes) async -> CalibrationOutcome {
            await CalibrationMeasurement.measure(
                folder: folder, manifest: manifest, cameras: [], audioSources: [], flashes: flashes,
                tones: flashes, from: from,
                formats: [Self.cameraFile: CameraFormat(size: Self.frameSize, maxFramesPerSecond: 30)], day: "2026-12-03")
        }

        /// Also from a countdown off the recording's tick grid, as the countdown's moment is.
        @Test(arguments: [3.5, 3.517])
        func theStretchFromTheCountdownOnMeasuresWhatTheWholeFileMeasures(countdown: Double) async throws {
            try await writeCameraFile()
            try await writeScreenFile()
            try await writeMicrophoneFile()
            try await writeSystemAudioFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            let whole = await measure(manifest, from: 0)
            let fromTheCountdown = await measure(manifest, from: countdown)
            #expect(whole.rows.map(\.result) == [.calibrated, .calibrated, .calibrated], "\(whole.rows)")
            #expect(whole.calibration.systemAudio != nil)
            #expect(fromTheCountdown.calibration == whole.calibration)
            #expect(fromTheCountdown.rows == whole.rows)
            #expect(fromTheCountdown.errors == whole.errors)
            #expect(fromTheCountdown.details == whole.details)
        }

        /// A camera's frames are on the 30 fps ticks: flashes whose frames fall a frame apart, 28 ms in their delays,
        /// agree within a frame, 1/30 s, but not within the half frame, 1/60 s, that a microphone's tones need.
        @Test func aCamerasFlashesAFrameApartAgree() async throws {
            let frame = 1.0 / 30
            let aimed = Self.flashes.enumerated().map { $1 + ($0 < 5 ? 0 : 0.005) }
            let lit = Self.flashes.enumerated().map { $1 + ($0 < 5 ? 0 : frame + 0.005) }
            try await writeCameraFile(flashes: lit)
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
            manifest.files = []
            manifest.audioFiles = []
            let outcome = await measure(manifest, from: 0, flashes: aimed)
            #expect(outcome.rows.map(\.result) == [.calibrated], "\(outcome.rows)")
            #expect(outcome.rows.first?.agreement?.agreeing == 10, "\(outcome.rows) \(outcome.details)")
        }

        /// A screen file and an audio file that ended before the countdown are not measured; files that started after it
        /// are read from their start.
        @Test func screenAndAudioFilesAreTheOnesRecordingFromTheCountdownOn() async throws {
            try await writeScreenFile()
            try await writeMicrophoneFile()
            try await writeSystemAudioFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
            manifest.cameraFiles = []
            var endedScreen = manifest.files[0]
            endedScreen.name = "t Screen 1 - LG gone.mov"
            endedScreen.end = 3
            manifest.files.insert(endedScreen, at: 0)
            for (index, file) in manifest.audioFiles.enumerated() {
                var ended = file
                ended.name = file.name.replacingOccurrences(of: ".mov", with: " gone.mov")
                ended.end = 3
                manifest.audioFiles.insert(ended, at: index * 2)
            }
            // The files that are there start 3.517 s after the recording; their content is moved by as much.
            let later = 3.517
            for index in manifest.files.indices where manifest.files[index].end == nil { manifest.files[index].start = later }
            for index in manifest.audioFiles.indices where manifest.audioFiles[index].end == nil { manifest.audioFiles[index].start = later }
            let outcome = await measure(manifest, from: 3.5, flashes: Self.flashes.map { $0 + later })
            #expect(outcome.errors.isEmpty, "\(outcome.errors)")
            #expect(outcome.rows.map(\.result) == [.calibrated, .calibrated], "\(outcome.rows)")
            #expect(!outcome.details.contains { $0.contains(" gone.mov") }, "\(outcome.details)")
        }

        @Test func aCameraFileIsReadOnlyFromTheCountdownOn() async throws {
            try await writeCameraFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            let url = folder.appending(path: Self.cameraFile)
            let whole = try await CalibrationReader.brightness(of: url, from: 0)
            let stretch = try await CalibrationReader.brightness(of: url, from: 2)
            #expect(whole.times.first == 0)
            let first = try #require(stretch.times.first)
            #expect(abs(first - 2) < 1.0 / 30, "\(first)")
            #expect(Array(whole.times.suffix(stretch.times.count)) == stretch.times)
            #expect(Array(whole.regions.suffix(stretch.regions.count)) == stretch.regions)
        }

        /// A camera seeing the flashes in 4 of its 144 regions: the whole picture rises about 0.02, too little; those
        /// regions are used.
        @Test func aCameraSeeingTheFlashesInACornerIsCalibratedByItsRegions() async throws {
            try await writeCameraFile(onlyInTheCorner: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let read = try await CalibrationReader.brightness(of: folder.appending(path: Self.cameraFile), from: 0)
            let brightest = try #require(read.regions.max { $0[0] < $1[0] })
            #expect(brightest.count == 144)
            let corner: Set = [0, 1, 16, 17]
            #expect(brightest.indices.allSatisfy { corner.contains($0) == (brightest[$0] > 0.5) }, "\(brightest)")
            var manifest = manifest
            manifest.files = []
            manifest.audioFiles = []
            let outcome = await measure(manifest, from: 0)
            #expect(outcome.rows.map(\.result) == [.calibrated], "\(outcome.rows)")
            #expect(outcome.details.first?.hasPrefix("\(Self.cameraFile): brightness of 4 of 144 regions, following the flashes at ") == true, "\(outcome.details)")
            #expect(outcome.details.first?.contains(", a flash needs 0.010 (quiet 0.000)") == true, "\(outcome.details)")
        }

        @Test func anAudioFileIsReadOnlyFromTheCountdownOn() async throws {
            try await writeMicrophoneFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            let url = folder.appending(path: Self.microphoneFile)
            let stretch = try await CalibrationReader.sound(of: url, from: 3)
            #expect(abs(stretch.firstSample - 3 * RecorderValues.audioSampleRate) < RecorderValues.audioSampleRate / 10, "\(stretch.firstSample)")
            #expect(stretch.samples.count < 8 * RecorderValues.audioSampleRate)
        }

        /// A camera file that ended before the countdown, as one whose capture restarted during the preview, is not measured.
        @Test func aFileThatEndedBeforeTheCountdownIsNotMeasured() async throws {
            var manifest = RecordingManifest(app: "x", started: Date(), timeZone: .current, settings: .defaults)
            for (name, start, end) in [("t Camera 1 - Osmo.mov", 0.0, 1.0), ("t Camera 1 - Osmo 2.mov", 1.2, nil)] as [(String, Double, Double?)] {
                var file = RecordingManifest.CameraFile(
                    name: name, camera: "Osmo", cameraUniqueID: "C1", frameSize: Self.frameSize, start: start, timecode: "00:00:00:00")
                file.end = end
                manifest.cameraFiles.append(file)
            }
            let outcome = await CalibrationMeasurement.measure(
                folder: folder, manifest: manifest, cameras: [], audioSources: [], flashes: [3], tones: [], from: 2,
                formats: Dictionary(uniqueKeysWithValues: manifest.cameraFiles.map { ($0.name, CameraFormat(size: Self.frameSize, maxFramesPerSecond: 30)) }),
                day: "2026-12-03")
            #expect(outcome.errors.count == 1 && outcome.errors[0].hasPrefix("t Camera 1 - Osmo 2.mov could not be read: "), "\(outcome.errors)")
        }
    }
}
