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

    /// A missing file means nothing is calibrated yet. It never refuses (D95): a file that cannot be read at all is set
    /// aside and counts as no calibration; one with a damaged entry is set aside, replaced by one without the entry,
    /// and the entry is named in the notes.
    public func load() -> Calibration.Read {
        let read: Calibration.Read
        do {
            guard let data = try SetAsideFile.contents(of: url) else { return Calibration.Read(calibration: Calibration(), notes: []) }
            read = try Calibration.read(json: data)
        } catch {
            return Calibration.Read(
                calibration: Calibration(),
                notes: ["The calibration file could not be read and \(SetAsideFile.saying(url)); calibrate again."])
        }
        guard !read.notes.isEmpty else { return read }
        var told = read
        do {
            told.notes.append(SetAsideFile.replacing(url, with: try read.calibration.jsonData(), what: "The calibration file"))
        } catch {
            told.notes.append("The calibration file could not be cleaned (\(ErrorDetail(error).text)).")
        }
        return told
    }

    /// Keeps the values of cameras and microphones `newer` did not measure; the notes of reading the file first.
    @discardableResult
    public func save(merging newer: Calibration) throws(CalibrationFileError) -> [String] {
        let read = load()
        let merged = read.calibration.merging(newer)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try merged.jsonData().write(to: url, options: .atomic)
        } catch {
            throw CalibrationFileError(fileURL: url, problem: ErrorDetail(error).text)
        }
        return read.notes
    }
}
