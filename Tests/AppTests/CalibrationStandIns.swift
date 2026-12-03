import Foundation
import RecorderCore
import RecorderLogic
@testable import msr

/// A calibration run's recording that records nothing; its common start passes when the test says.
@MainActor final class StandInRecording: CalibrationRecording {
    let folder: URL
    var commonStartPassed = false
    /// While set, `stop` waits until it is cleared, as a recording finalizing its files.
    var holdsStop = false
    private(set) var stops = 0
    /// Called as `stop` begins.
    var onStop: () -> Void = {}
    var elapsedSeconds: Double { 0 }
    var cameras: [CameraTracker.Source] { [] }
    var audioSources: [AudioTracker.Source] { [] }
    var cameraFileFormats: [String: CameraFormat] { [:] }

    init(folder: URL) {
        self.folder = folder
    }

    func seconds(sinceStartOfHost host: UInt64) -> Double { Double(host) / 1_000_000_000 }

    func stop() async -> RecordingSummary {
        stops += 1
        onStop()
        while holdsStop { try? await Task.sleep(for: .milliseconds(10)) }
        return RecordingSummary(
            manifest: RecordingManifest(app: "tests", started: Date(), timeZone: .current, settings: .defaults),
            recordingFolder: folder.path, seconds: 0, manifestWritten: true, problemsAskToReportIt: false, filesEndedByAFullDisk: [])
    }
}

/// The signals: they begin, then end when `ends` is set or the run is cancelled; with `error` set they throw it.
@MainActor final class StandInSignals {
    private(set) var began = false
    var ends = false
    var error: (any Error)?

    func run(lead: Double) async throws -> CalibrationSignals.Times {
        began = true
        if let error { throw error }
        while !ends { try await Task.sleep(for: .milliseconds(10)) }
        return CalibrationSignals.Times(flashes: [], tones: [])
    }
}

/// The preview's limit, reached when the test says instead of after 10 minutes.
@MainActor final class StandInPreviewLimit {
    var isReached = false

    func wait() async throws {
        while !isReached { try await Task.sleep(for: .milliseconds(10)) }
    }
}

/// Makes the stand-in recordings, keeping the newest.
@MainActor final class StandInRecordings {
    private(set) var newest: StandInRecording?
    private(set) var started = 0

    func start(_ folder: URL, _ observer: any RecorderObserver) -> any CalibrationRecording {
        started += 1
        let recording = StandInRecording(folder: folder)
        newest = recording
        return recording
    }
}

/// Waits until `condition` holds, at most 5 s; records an issue when it does not.
@MainActor func wait(_ what: String, until condition: () -> Bool) async throws {
    for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
    if !condition() { throw StandInTimeout(what: what) }
}

struct StandInTimeout: Error, CustomStringConvertible {
    let what: String
    var description: String { "\(what) did not come" }
}
