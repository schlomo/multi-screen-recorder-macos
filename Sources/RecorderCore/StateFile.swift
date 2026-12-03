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
        let data: Data
        let read: AppState.Read
        do {
            guard let contents = try SetAsideFile.contents(of: url) else { return AppState.Read(state: .empty, notes: []) }
            data = contents
            read = try AppState.read(json: data)
        } catch {
            let said = SetAsideFile.saying(url)
            return AppState.Read(
                state: .empty, notes: ["The app's memory of past recordings could not be read and \(said.sentence)."],
                damagedOriginalRemains: !said.succeeded)
        }
        guard !read.notes.isEmpty else { return read }
        var told = read
        do {
            let replacement = SetAsideFile.replacing(url, original: data, with: try read.state.jsonData(), what: "The state file")
            if replacement.isCleaned {
                told.notes += read.unknownKeys.map { "Unknown entry \($0) dropped from the state file." }
            }
            told.notes.append(replacement.sentence)
            told.damagedOriginalRemains = !replacement.isCleaned
        } catch {
            told.notes.append("The state file could not be cleaned (\(ErrorDetail(error).text)).")
            told.damagedOriginalRemains = true
        }
        return told
    }

    /// Whether the file on disk is a damaged original that `load` could not set aside, which a save must not overwrite.
    private var holdsADamagedOriginal: Bool {
        do {
            guard let data = try SetAsideFile.contents(of: url) else { return false }
            return try !AppState.read(json: data).notes.isEmpty
        } catch {
            return true
        }
    }

    public func save(_ state: AppState) throws(StateFileError) {
        guard !holdsADamagedOriginal else {
            throw StateFileError(fileURL: url, problem: "its damaged original could not be set aside, so it is not overwritten")
        }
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
        guard !read.damagedOriginalRemains else {
            throw StateFileError(fileURL: url, problem: "its damaged original could not be set aside, so it is not overwritten")
        }
        try save(change(read.state))
        return read.notes
    }
}
