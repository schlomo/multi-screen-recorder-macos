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

    /// `<name>.set-aside-<date>-<time>` in the file's folder, with `-2`, `-3`… when that name is taken.
    private static func asideLocation(of url: URL, at date: Date) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = timestampFormat
        let name = "\(url.lastPathComponent).set-aside-\(formatter.string(from: date))"
        let folder = url.deletingLastPathComponent()
        var aside = folder.appending(path: name)
        var number = 2
        while FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)) {
            aside = folder.appending(path: "\(name)-\(number)")
            number += 1
        }
        return aside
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
        write: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }
    ) -> Replacement {
        var aside = asideLocation(of: url, at: date)
        let name = aside.lastPathComponent
        var number = 2
        while true {
            do {
                try original.write(to: aside, options: .withoutOverwriting)
                break
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                aside = aside.deletingLastPathComponent().appending(path: "\(name)-\(number)")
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
