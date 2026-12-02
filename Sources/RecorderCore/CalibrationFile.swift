import Foundation
import RecorderLogic

public struct CalibrationFileError: LocalizedError, CustomStringConvertible {
    public let fileURL: URL
    public let problem: String

    public var description: String { "Calibration file \(fileURL.path(percentEncoded: false)): \(problem)" }
    public var errorDescription: String? { description }
}

/// The calibration file, next to the settings file; `HOME` decides where (D94).
public struct CalibrationFile: Sendable {
    public let url: URL

    public init(homeFolder: URL) {
        url = homeFolder.appending(path: "Library/Application Support/Multi Screen Recorder/calibration.json")
    }

    /// A missing file means nothing is calibrated yet; one that cannot be read or decoded is an error.
    public func load() throws(CalibrationFileError) -> Calibration {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return Calibration() }
        do { return try Calibration(json: Data(contentsOf: url)) } catch {
            throw CalibrationFileError(fileURL: url, problem: ErrorDetail(error).text)
        }
    }

    /// Keeps the values of cameras and microphones `newer` did not measure.
    public func save(merging newer: Calibration) throws(CalibrationFileError) {
        let merged = try load().merging(newer)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try merged.jsonData().write(to: url, options: .atomic)
        } catch {
            throw CalibrationFileError(fileURL: url, problem: ErrorDetail(error).text)
        }
    }
}
