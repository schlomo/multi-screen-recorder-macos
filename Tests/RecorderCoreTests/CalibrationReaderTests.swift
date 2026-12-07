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

        /// A frame of `luma`, its top left 40 by 40 pixels, 4 of the 144 regions, at `corner` when given, and each 40 by 40
        /// block of its top row in `blocks` (by its column, 0 the top left) at its luma.
        private func frame(luma: UInt8, corner: UInt8? = nil, blocks: [Int: UInt8] = [:]) throws -> CVPixelBuffer {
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
            let row = CVPixelBufferGetBytesPerRowOfPlane(picture, 0)
            for (column, blockLuma) in blocks.merging(corner.map { [0: $0] } ?? [:], uniquingKeysWith: { $1 }) {
                for line in 0..<40 { memset(CVPixelBufferGetBaseAddressOfPlane(picture, 0)! + line * row + column * 40, Int32(blockLuma), 40) }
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

        /// A screen file from the recording's start up to 9 s: white for 3 frames from each of `flashes` on.
        private func writeScreenFile(_ name: String = screenFile, flashes: [Double] = flashes) async throws {
            try await writeVideoFile(name, source: .screen(uuid: "S1", number: 1, name: "LG"), firstTick: 0, litAfter: 0, flashes: flashes)
        }

        private func writeVideoFile(_ name: String, source: VideoFileMetadata.Source, firstTick: Int64, litAfter: Double, flashes: [Double] = flashes, lit: CVPixelBuffer? = nil) async throws {
            let dark = try frame(luma: 40), white = try lit ?? frame(luma: 220)
            try await writeVideoFile(name, source: source, firstTick: firstTick) { time in
                flashes.contains { time >= $0 + litAfter && time < $0 + litAfter + 0.1 } ? white : dark
            }
        }

        /// A video file from `firstTick` up to 9 s into the recording, each frame `picture` at its time.
        private func writeVideoFile(_ name: String, source: VideoFileMetadata.Source, firstTick: Int64, picture: (Double) -> CVPixelBuffer) async throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let writer = try VideoFileWriter(
                url: folder.appending(path: name), frameSize: Self.frameSize, firstTick: firstTick,
                timecode: Timecode(start: Date(), timeZone: .current),
                metadata: VideoFileMetadata(
                    source: source, frameSize: Self.frameSize, recordingStarted: "2026-12-03T10:00:00.000+01:00", app: "tests"))
            let lastTick: Int64 = 270
            for tick in firstTick...lastTick {
                let frame = picture(TickGrid.recording.seconds(ofTick: tick))
                while try !writer.append(frame, tick: tick) { try await Task.sleep(for: .milliseconds(1)) }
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

        /// Each video file's frames (at most 271), one per tick, as a calibration run keeps them: captured `lag` seconds
        /// after their tick's time, a screen file's by `screenLag`, a camera file's by `cameraLag`; `count` of them
        /// kept, none with nil.
        private static func withCaptureTimes(
            _ manifest: RecordingManifest, screenLag: Double = 0, cameraLag: Double = 0, count: Int? = 271
        ) -> RecordingManifest {
            func times(from start: Double, lag: Double) -> [Double]? { count.map { (0..<$0).map { start + Double($0) / 30 + lag } } }
            var manifest = manifest
            for index in manifest.files.indices { manifest.files[index].frameCaptureTimes = times(from: manifest.files[index].start, lag: screenLag) }
            for index in manifest.cameraFiles.indices {
                manifest.cameraFiles[index].frameCaptureTimes = times(from: manifest.cameraFiles[index].start, lag: cameraLag)
            }
            return manifest
        }

        private func measure(
            _ manifest: RecordingManifest, from: Double, flashes: [Double] = flashes, framesPerSecond: Double = 30,
            screenLag: Double = 0, cameraLag: Double = 0, keptCaptureTimes: Int? = 271
        ) async -> CalibrationOutcome {
            await CalibrationMeasurement.measure(
                folder: folder, manifest: Self.withCaptureTimes(manifest, screenLag: screenLag, cameraLag: cameraLag, count: keptCaptureTimes), cameras: [], audioSources: [], flashes: flashes,
                tones: flashes, from: from,
                formats: [Self.cameraFile: CameraFormat(size: Self.frameSize, maxFramesPerSecond: framesPerSecond)], day: "2026-12-03")
        }

        /// A microphone's audio input delay is where its calibration tones come against their aimed times, to the millisecond:
        /// its file carries each tone 0.2 s after its flash. The system audio's delay is where its tones come against the
        /// screens' flashes: its file carries each tone 0.12 s after its flash.
        @Test func eachAudioDelayIsWhereItsTonesCome() async throws {
            try await writeCameraFile()
            try await writeScreenFile()
            try await writeMicrophoneFile()
            try await writeSystemAudioFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            let outcome = await measure(manifest, from: 0)
            let delay = try #require(outcome.calibration.microphones.first?.audioInputDelay, "\(outcome.rows)")
            #expect(abs(delay - 0.2) < 0.001, "\(delay)")
            let systemAudio = try #require(outcome.calibration.systemAudio?.delay, "\(outcome.rows)")
            #expect(abs(systemAudio - 0.12) < 0.001, "\(systemAudio)")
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
            try await writeScreenFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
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
            try await writeScreenFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            let read = try await CalibrationReader.brightness(of: folder.appending(path: Self.cameraFile), from: 0)
            let brightest = try #require(read.regions.max { $0[0] < $1[0] })
            #expect(brightest.count == 144)
            let corner: Set = [0, 1, 16, 17]
            #expect(brightest.indices.allSatisfy { corner.contains($0) == (brightest[$0] > 0.5) }, "\(brightest)")
            var manifest = manifest
            manifest.audioFiles = []
            let outcome = await measure(manifest, from: 0)
            #expect(outcome.rows.map(\.result) == [.calibrated], "\(outcome.rows)")
            #expect(outcome.details.first?.hasPrefix("\(Self.cameraFile): brightness of 4 of 144 regions, following the flashes at ") == true, "\(outcome.details)")
            #expect(outcome.details.first?.contains(", a flash needs 0.010 (quiet 0.000)") == true, "\(outcome.details)")
        }

        /// The camera's frames dark but for 40 by 40 blocks of their top row: after each flash, each block in `lit` at
        /// its luma while its time since the flash is in its range.
        private func writeCameraFile(lit: (Int) -> [(column: Int, luma: UInt8, after: Range<Double>)]) async throws {
            var pictures: [Double: CVPixelBuffer] = [:]
            for tick in Self.cameraFirstTick...270 {
                let time = TickGrid.recording.seconds(ofTick: tick)
                var blocks: [Int: UInt8] = [:]
                for (index, flash) in Self.flashes.enumerated() {
                    for block in lit(index) where block.after.contains(time - flash) { blocks[block.column] = block.luma }
                }
                if !blocks.isEmpty { pictures[time] = try frame(luma: 40, blocks: blocks) }
            }
            let dark = try frame(luma: 40)
            try await writeVideoFile(Self.cameraFile, source: .camera(uniqueID: "C1", number: 1, name: "Osmo"), firstTick: Self.cameraFirstTick) { time in
                pictures[time] ?? dark
            }
        }

        /// The camera file measured with a screen file showing each flash at its aimed time, no audio.
        private func measureTheCameraAlone(framesPerSecond: Double = 30) async throws -> CalibrationOutcome {
            if !FileManager.default.fileExists(atPath: folder.appending(path: Self.screenFile).path) { try await writeScreenFile() }
            var manifest = manifest
            manifest.audioFiles = []
            return await measure(manifest, from: 0, framesPerSecond: framesPerSecond)
        }

        /// A camera refused is never calibrated, however many of the flashes its chosen brightness agrees on: its row
        /// says why and shows that count, its detail lines why and that brightness. A faint flash in the top left corner and,
        /// later, a stronger brightening in the next block but one: two delays.
        @Test func aCameraSeeingTheFlashesAtTwoDelaysIsRefused() async throws {
            try await writeCameraFile { _ in [(0, 60, 0.09..<0.19), (2, 100, 0.24..<0.34)] }
            defer { try? FileManager.default.removeItem(at: folder) }
            let outcome = try await measureTheCameraAlone()
            #expect(outcome.rows.map(\.result) == [.flashesAtTwoDelays], "\(outcome.rows) \(outcome.details)")
            #expect(outcome.rows.first?.cells[2] == "10 of 10", "\(outcome.rows)")
            #expect(outcome.calibration.cameras.isEmpty)
            #expect(outcome.details.first?.hasPrefix("\(Self.cameraFile): regions following the flashes at +0.250 s show them more strongly than 4 of 144 regions, following the flashes at +0.083 s") == true, "\(outcome.details)")
            #expect(outcome.details.dropFirst().first?.hasPrefix("\(Self.cameraFile): brightness of 4 of 144 regions, following the flashes at +0.083 s, from ") == true, "\(outcome.details)")
        }

        /// Two blocks each staying lit past 4 of the flashes, each at other ones (someone leaning into the light): each
        /// follows the flashes, their mean only at the 2 where neither stays. Refused, its row showing how many of the
        /// stronger block's flashes agree.
        @Test func aCameraSeeingTheFlashesUnevenlyIsRefused() async throws {
            try await writeCameraFile { flash in
                [(0, flash >= 6 ? 70 : 65, 0.09..<(flash >= 6 ? 0.33 : 0.19)), (2, flash < 4 ? 73 : 68, 0.09..<(flash < 4 ? 0.33 : 0.19))]
            }
            defer { try? FileManager.default.removeItem(at: folder) }
            let outcome = try await measureTheCameraAlone()
            #expect(outcome.rows.map(\.result) == [.flashesUneven], "\(outcome.rows) \(outcome.details)")
            #expect(outcome.rows.first?.cells[2] == "10 of 10", "\(outcome.rows)")
            #expect(outcome.calibration.cameras.isEmpty)
            #expect(outcome.details.first == "\(Self.cameraFile): the regions following the flashes first do not follow them together", "\(outcome.details)")
            #expect(outcome.details.dropFirst().first?.hasPrefix("\(Self.cameraFile): brightness of 1 of 144 regions, following the flashes at +0.083 s, from ") == true, "\(outcome.details)")
        }

        /// A camera whose picture falls back from each flash later than `flashFallFrames` after it, here lit for 6
        /// frames, sees no flash; recorded at 15 frames per second, its row says it may not calibrate at that rate.
        @Test func aCameraFallingBackTooLateSeesNoFlash() async throws {
            try await writeCameraFile { _ in [(0, 220, 0.09..<0.29)] }
            defer { try? FileManager.default.removeItem(at: folder) }
            let outcome = try await measureTheCameraAlone()
            #expect(outcome.rows.map(\.result) == [.noSignal], "\(outcome.rows) \(outcome.details)")
            #expect(outcome.rows.first?.cells[2] == "0 of 10", "\(outcome.rows)")
            #expect(outcome.rows.first?.resultText == "saw no flash: turn it so it sees a screen, or hold a white sheet of paper in front of it")
            #expect(outcome.calibration.cameras.isEmpty)
            #expect(outcome.details.first == "\(Self.cameraFile): no part of its picture follows the flashes", "\(outcome.details)")
            let slow = try await measureTheCameraAlone(framesPerSecond: 15)
            #expect(slow.rows.first?.resultText == "saw no flash: turn it so it sees a screen, or hold a white sheet of paper in front of it; at 15 frames per second it may not calibrate")
        }

        /// The corner brightening by 3 levels for 8 frames from 0.085 s after each flash, and 4 frames into it by 8
        /// more for 3 frames: it follows the flashes at that pulse, as the brightening stays up, while its flashes are
        /// timed at the brightening's rise, 4 frames earlier. Refused, never calibrated at either delay.
        @Test func aCameraWhoseFlashesAgreeAwayFromItsFollowingDelayIsRefused() async throws {
            try await writeCameraFile { _ in [(0, 43, 0.085..<0.352), (0, 51, 0.218..<0.318)] }
            defer { try? FileManager.default.removeItem(at: folder) }
            let outcome = try await measureTheCameraAlone()
            #expect(outcome.rows.map(\.result) == [.flashesAtTwoDelays], "\(outcome.rows) \(outcome.details)")
            #expect(outcome.rows.first?.cells[2] == "10 of 10", "\(outcome.rows)")
            #expect(outcome.calibration.cameras.isEmpty)
            #expect(outcome.details.first == "\(Self.cameraFile): its flashes agree on +0.083 s, more than a frame from 4 of 144 regions, following the flashes at +0.217 s", "\(outcome.details)")
        }

        /// The screens showing the flashes 0, 1 or 2 frames after their aimed times, unevenly, and the camera seeing each
        /// 0.1 s after its screen does: its saved picture delay is that 0.1 s, its halfway delay (a frame that jumps all
        /// the way up is timed halfway from the frame before, see `CalibrationAnalysis.halfwayCrossing`) plus half its
        /// frame interval, all 10 agreeing, not its delay from the aimed times, which the screens' lag spreads.
        @Test func aCamerasPictureDelayIsMeasuredAgainstTheScreenFilesFlashes() async throws {
            let shown = zip(Self.flashes, [0, 1, 2, 1, 0, 1, 2, 1, 0, 1]).map { $0 + Double($1) / 30 }
            try await writeScreenFile(flashes: shown)
            try await writeCameraFile(flashes: shown)
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
            manifest.audioFiles = []
            let outcome = await measure(manifest, from: 0)
            #expect(outcome.rows.map(\.result) == [.calibrated], "\(outcome.rows) \(outcome.details)")
            #expect(outcome.rows.first?.cells[1...2] == ["100 ms", "10 of 10"], "\(outcome.rows)")
            let delay = try #require(outcome.calibration.cameras.first?.pictureDelay)
            #expect(abs(delay - 0.1) < 0.001, "\(delay)")
        }

        /// The files' frames captured after their ticks, a screen file's by 3 ms and the camera file's by 12 ms: the
        /// delay is measured on the capture times, 9 ms more than on the ticks, never on the ticks.
        @Test func aCamerasPictureDelayIsMeasuredOnTheFilesCaptureTimes() async throws {
            let shown = zip(Self.flashes, [0, 1, 2, 1, 0, 1, 2, 1, 0, 1]).map { $0 + Double($1) / 30 }
            try await writeScreenFile(flashes: shown)
            try await writeCameraFile(flashes: shown)
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
            manifest.audioFiles = []
            let outcome = await measure(manifest, from: 0, screenLag: 0.003, cameraLag: 0.012)
            #expect(outcome.rows.map(\.result) == [.calibrated], "\(outcome.rows) \(outcome.details)")
            let delay = try #require(outcome.calibration.cameras.first?.pictureDelay)
            #expect(abs(delay - (0.1 + 0.009)) < 0.0005, "\(delay)")
        }

        /// A file without its frames' capture times, or with fewer than its frames, is not measured: its error says which.
        @Test(arguments: [(nil, "are missing"), (100, "fewer than the file's")] as [(Int?, String)])
        func aVideoFileWithoutAllItsFramesCaptureTimesIsNotMeasured(kept: Int?, told: String) async throws {
            try await writeScreenFile()
            try await writeCameraFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
            manifest.audioFiles = []
            let outcome = await measure(manifest, from: 0, keptCaptureTimes: kept)
            #expect(outcome.rows.map(\.result) == [.noPictureRecorded], "\(outcome.rows)")
            #expect(outcome.calibration.cameras.isEmpty)
            #expect(outcome.errors.count == 2, "\(outcome.errors)")
            #expect(outcome.errors.allSatisfy { $0.contains(" could not be read: ") && $0.contains(told) }, "\(outcome.errors)")
        }

        /// With fewer than 6 flashes in the screen files nothing can agree against them: the camera, seeing all 10, and
        /// the system audio, hearing all 10, are told the screens' fault, never that they saw no flash or heard no tone;
        /// with none, also a camera seeing none.
        @Test func tooFewFlashesInTheScreenFilesCalibrateNothingAgainstThem() async throws {
            try await writeScreenFile(flashes: Array(Self.flashes.prefix(5)))
            try await writeCameraFile()
            try await writeSystemAudioFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
            manifest.audioFiles.removeLast()
            let outcome = await measure(manifest, from: 0)
            #expect(outcome.rows.map(\.result) == [.tooFewScreenFlashes, .tooFewScreenFlashes], "\(outcome.rows) \(outcome.details)")
            #expect(outcome.rows.map(\.resultText) == Array(repeating: "the screen files show too few flashes: calibrate again", count: 2))
            #expect(outcome.calibration.cameras.isEmpty && outcome.calibration.systemAudio == nil)
            try FileManager.default.removeItem(at: folder)
            try await writeScreenFile(flashes: [])
            try await writeCameraFile(flashes: [])
            manifest.audioFiles = []
            #expect(await measure(manifest, from: 0).rows.map(\.result) == [.tooFewScreenFlashes])
        }

        /// A second screen file showing each flash `frames` later than the first, the camera seeing the later one 0.1 s
        /// after it: a frame apart, as the owner's DELL and Wacom were at most, the camera is calibrated against the
        /// earliest; 2 frames apart which screen it sees decides its delay, and it is refused. The system audio is
        /// measured against the earliest either way.
        @Test(arguments: [(1, CalibrationResultRow.Result.calibrated), (2, .screensApart)])
        func screensFlashingApartRefuseTheCamera(frames: Int, result: CalibrationResultRow.Result) async throws {
            let later = Self.flashes.map { $0 + Double(frames) / 30 }
            try await writeScreenFile()
            try await writeScreenFile("t Screen 2 - Dell.mov", flashes: later)
            try await writeCameraFile(flashes: later)
            try await writeSystemAudioFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
            manifest.audioFiles.removeLast()
            manifest.files.append(.init(
                name: "t Screen 2 - Dell.mov", screen: "Dell", screenUUID: "S2", frameSize: Self.frameSize, start: 0, timecode: "00:00:00:00"))
            let outcome = await measure(manifest, from: 0)
            #expect(outcome.rows.map(\.result) == [result, .calibrated], "\(outcome.rows) \(outcome.details)")
            #expect(outcome.calibration.systemAudio != nil)
            #expect(outcome.details.last == String(format: "the screen files show the flashes %.3f s apart", Double(frames) / 30), "\(outcome.details)")
            let dell = try #require(outcome.details.first { $0.hasPrefix(String(format: "t Screen 2 - Dell.mov: flash at 4.000 s: found at %.3f s", later[0])) },
                                    "\(outcome.details)")
            #expect(!dell.contains("halfway up"), "a screen file's frames jump when the screen shows the change: \(dell)")
            #expect(outcome.details.contains { $0.hasPrefix("\(Self.cameraFile): the screens' flash at 4.000 s: halfway up at ") }, "\(outcome.details)")
            if result == .screensApart { #expect(outcome.rows.first?.resultText == "the screens flashed too far apart: calibrate again") }
        }

        /// A camera's picture delay needs the screen files' flashes: with no screen recorded, or one unreadable, the camera
        /// is not calibrated, its row saying so as the system audio's does.
        @Test func aCameraWithoutReadableScreenFilesIsNotCalibrated() async throws {
            try await writeCameraFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            var manifest = manifest
            manifest.audioFiles = []
            let unreadable = await measure(manifest, from: 0)
            #expect(unreadable.rows.map(\.result) == [.screenFileUnreadable], "\(unreadable.rows)")
            #expect(unreadable.rows.first?.resultText == "a screen file could not be read: calibrate again")
            #expect(unreadable.errors.count == 1 && unreadable.errors[0].hasPrefix("\(Self.screenFile) could not be read: "), "\(unreadable.errors)")
            #expect(unreadable.calibration.cameras.isEmpty)
            manifest.files = []
            let noScreen = await measure(manifest, from: 0)
            #expect(noScreen.rows.map(\.result) == [.noScreenRecorded], "\(noScreen.rows)")
            // A camera is recorded only with a screen (the recording resolution None records neither), so its screen recording failed.
            #expect(noScreen.rows.first?.resultText == "the screen recording failed: calibrate again")
            #expect(noScreen.calibration.cameras.isEmpty)
        }

        @Test func anAudioFileIsReadOnlyFromTheCountdownOn() async throws {
            try await writeMicrophoneFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            let url = folder.appending(path: Self.microphoneFile)
            let stretch = try await CalibrationReader.sound(of: url, from: 3)
            #expect(abs(stretch.firstSample - 3 * RecorderValues.audioSampleRate) < RecorderValues.audioSampleRate / 10, "\(stretch.firstSample)")
            #expect(stretch.samples.count < 8 * RecorderValues.audioSampleRate)
        }

        /// A read blocks its thread while AVFoundation decodes: more files read at once than there are cores are all read.
        @Test func moreReadsAtOnceThanThereAreCoresAllFinish() async throws {
            try await writeMicrophoneFile()
            try await writeCameraFile()
            defer { try? FileManager.default.removeItem(at: folder) }
            let reads = 2 * ProcessInfo.processInfo.activeProcessorCount
            let (sound, picture) = (folder.appending(path: Self.microphoneFile), folder.appending(path: Self.cameraFile))
            let read = try await withThrowingTaskGroup(of: Bool.self) { group in
                for index in 0..<reads {
                    group.addTask {
                        index.isMultiple(of: 2)
                            ? try await !CalibrationReader.sound(of: sound, from: 3).samples.isEmpty
                            : try await !CalibrationReader.brightness(of: picture, from: 3).times.isEmpty
                    }
                }
                return try await group.reduce(0) { $0 + ($1 ? 1 : 0) }
            }
            #expect(read == reads)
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
