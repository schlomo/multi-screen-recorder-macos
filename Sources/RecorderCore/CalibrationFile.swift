import Foundation
import RecorderLogic

public struct CalibrationFileError: LocalizedError, CustomStringConvertible {
    public let fileURL: URL
    public let problem: String

    public var description: String { "Calibration file \(fileURL.path(percentEncoded: false)): \(problem)" }
    public var errorDescription: String? { description }
}

/// The calibration file, next to the settings file; `HOME` decides where (D94, D95).
public struct CalibrationFile: Sendable {
    public let url: URL

    public init(homeFolder: URL) {
        url = homeFolder.appending(path: "Library/Application Support/Multi Screen Recorder/calibration.json")
    }

    /// A missing file means nothing is calibrated yet. It never refuses (D95): a damaged entry is dropped and named in
    /// the notes; a file that cannot be read at all is set aside, and counts as no calibration.
    public func load() -> Calibration.Read {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            return Calibration.Read(calibration: Calibration(), notes: [])
        }
        do { return try Calibration.read(json: Data(contentsOf: url)) } catch {
            return Calibration.Read(
                calibration: Calibration(),
                notes: ["The calibration file could not be read and \(UnreadableFile.setAsideSaying(url)); calibrate again."])
        }
    }

    /// Keeps the values of cameras and microphones `newer` did not measure.
    public func save(merging newer: Calibration) throws(CalibrationFileError) {
        let merged = load().calibration.merging(newer)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try merged.jsonData().write(to: url, options: .atomic)
        } catch {
            throw CalibrationFileError(fileURL: url, problem: ErrorDetail(error).text)
        }
    }
}
