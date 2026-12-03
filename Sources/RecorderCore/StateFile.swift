import Foundation
import RecorderLogic

public struct StateFileError: LocalizedError, CustomStringConvertible {
    public let fileURL: URL
    public let problem: String

    public var description: String { "State file \(fileURL.path(percentEncoded: false)): \(problem)" }
    public var errorDescription: String? { description }
}

/// The state file, next to the settings file; `HOME` decides where.
public struct StateFile: Sendable {
    public let url: URL

    public init(homeFolder: URL) {
        url = homeFolder.appending(path: "Library/Application Support/Multi Screen Recorder/state.json")
    }

    /// A missing file means nothing is remembered yet. It never refuses (D95): a file that cannot be read at all is set
    /// aside and the app starts fresh; one with a damaged entry is set aside, replaced by one without the entry, and
    /// the entry is named in the notes.
    public func load() -> AppState.Read {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            return AppState.Read(state: .empty, notes: [])
        }
        let read: AppState.Read
        do { read = try AppState.read(json: Data(contentsOf: url)) } catch {
            return AppState.Read(
                state: .empty,
                notes: ["The app's memory of past recordings could not be read and \(SetAsideFile.saying(url))."])
        }
        guard !read.notes.isEmpty else { return read }
        var told = read
        do {
            told.notes.append(SetAsideFile.replacing(url, with: try read.state.jsonData(), what: "The state file"))
        } catch {
            told.notes.append("The state file could not be replaced by a cleaned one (\(ErrorDetail(error).text)).")
        }
        return told
    }

    public func save(_ state: AppState) throws(StateFileError) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try state.jsonData().write(to: url, options: .atomic)
        } catch {
            throw StateFileError(fileURL: url, problem: ErrorDetail(error).text)
        }
    }

    /// Loads the state, changes it and saves it; the notes of the load.
    @discardableResult
    public func update(_ change: (AppState) -> AppState) throws(StateFileError) -> [String] {
        let read = load()
        try save(change(read.state))
        return read.notes
    }
}
