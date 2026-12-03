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

    /// Sets `url` aside; the end of a sentence about it, in plain words: where it went, or why it stayed.
    public static func saying(_ url: URL) -> String {
        do { return "was set aside as \(try setAside(url).path(percentEncoded: false))" } catch {
            return "could not be set aside either (\(ErrorDetail(error).text))"
        }
    }

    /// Copies `url` to its set-aside name, then writes `cleaned` over the live file (atomically, so there is never a
    /// moment without one): a sentence saying where the file as it was is kept.
    public static func replacing(
        _ url: URL, with cleaned: Data, what: String,
        write: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }
    ) -> String {
        let aside = asideLocation(of: url, at: Date())
        let path = aside.path(percentEncoded: false)
        do {
            try FileManager.default.copyItem(at: url, to: aside)
        } catch {
            return "\(what) could not be copied aside, so it was not cleaned (\(ErrorDetail(error).text))."
        }
        do {
            try write(cleaned, url)
            return "\(what) as it was is kept as \(path)."
        } catch {
            return "\(what) could not be replaced by a cleaned one (\(ErrorDetail(error).text)); a copy of it is kept as \(path)."
        }
    }
}
