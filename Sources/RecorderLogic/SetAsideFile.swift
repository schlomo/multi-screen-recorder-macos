import Foundation

/// A file of ours that cannot be read, or holds entries that cannot, is kept beside itself under a new name, never
/// deleted, and the program goes on with what it understood (D95).
public enum SetAsideFile {
    public static let timestampFormat = "yyyy-MM-dd-HHmmss"

    /// The file's content; nil when there is no such file, which is no damage. Any other failure to open it throws.
    public static func contents(of url: URL) throws -> Data? {
        do { return try Data(contentsOf: url) } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    /// `<name>.set-aside-<date>-<time>`, the first of the names `<that>`, `<that>-2`, `<that>-3`… a set-aside takes.
    private static func asideName(of url: URL, at date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = timestampFormat
        return "\(url.lastPathComponent).set-aside-\(formatter.string(from: date))"
    }

    /// The name's number-th candidate in the file's folder: the name itself, then `-2`, `-3`…
    private static func asideCandidate(named name: String, number: Int, in folder: URL) -> URL {
        folder.appending(path: number == 1 ? name : "\(name)-\(number)")
    }

    /// The first set-aside name in the file's folder that is not taken.
    private static func asideLocation(of url: URL, at date: Date) -> URL {
        let name = asideName(of: url, at: date)
        let folder = url.deletingLastPathComponent()
        var number = 1
        while FileManager.default.fileExists(atPath: asideCandidate(named: name, number: number, in: folder).path(percentEncoded: false)) {
            number += 1
        }
        return asideCandidate(named: name, number: number, in: folder)
    }

    /// Renames `url` to its set-aside name; the new location.
    @discardableResult
    public static func setAside(_ url: URL, at date: Date = Date()) throws -> URL {
        let aside = asideLocation(of: url, at: date)
        try FileManager.default.moveItem(at: url, to: aside)
        return aside
    }

    /// What `saying` did.
    public struct Said: Equatable, Sendable {
        /// The end of a sentence about the file, in plain words: where it went, or why it stayed.
        public var sentence: String
        public var succeeded: Bool
    }

    /// Sets `url` aside.
    public static func saying(_ url: URL) -> Said {
        do { return Said(sentence: "was set aside as \(try setAside(url).path(percentEncoded: false))", succeeded: true) } catch {
            return Said(sentence: "could not be set aside either (\(ErrorDetail(error).text))", succeeded: false)
        }
    }

    /// What `replacing` did.
    public struct Replacement: Equatable, Sendable {
        public var sentence: String
        /// The cleaned file is the live one now.
        public var isCleaned: Bool
    }

    /// Writes the `original` bytes of a damaged file aside, never over another file (the next number when the name is
    /// taken), then `cleaned` over the live file (atomically, so there is never a moment without one). Without the copy
    /// aside, the live file is left alone.
    public static func replacing(
        _ url: URL, original: Data, with cleaned: Data, what: String, at date: Date = Date(),
        write: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) },
        writeAside: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .withoutOverwriting) }
    ) -> Replacement {
        let name = asideName(of: url, at: date)
        var number = 1
        var aside: URL
        while true {
            aside = asideCandidate(named: name, number: number, in: url.deletingLastPathComponent())
            do {
                try writeAside(original, aside)
                break
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                number += 1
            } catch {
                return Replacement(
                    sentence: "\(what) could not be written aside, so it was not cleaned (\(ErrorDetail(error).text)).", isCleaned: false)
            }
        }
        let path = aside.path(percentEncoded: false)
        do {
            try write(cleaned, url)
            return Replacement(sentence: "\(what) as it was is kept as \(path).", isCleaned: true)
        } catch {
            return Replacement(
                sentence: "\(what) could not be replaced by a cleaned one (\(ErrorDetail(error).text)); a copy of it is kept as \(path).",
                isCleaned: false)
        }
    }
}
