import Foundation

/// A file of ours that cannot be read, or holds entries that cannot, is renamed beside itself, never deleted, and
/// the program goes on with what it understood (D95).
public enum SetAsideFile {
    public static let timestampFormat = "yyyy-MM-dd-HHmmss"

    /// Renames `url` to `<name>.set-aside-<date>-<time>` in its folder, with `-2`, `-3`… when that name is taken;
    /// the new location.
    @discardableResult
    public static func setAside(_ url: URL, at date: Date = Date()) throws -> URL {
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
        try FileManager.default.moveItem(at: url, to: aside)
        return aside
    }

    /// Sets `url` aside; the end of a sentence about it, in plain words: where it went, or why it stayed.
    public static func saying(_ url: URL) -> String {
        do { return "was set aside as \(try setAside(url).path(percentEncoded: false))" } catch {
            return "could not be set aside either (\(ErrorDetail(error).text))"
        }
    }

    /// Sets `url` aside and writes `cleaned` in its place: a sentence saying where the file as it was is kept.
    public static func replacing(_ url: URL, with cleaned: Data, what: String) -> String {
        do {
            let aside = try setAside(url)
            try cleaned.write(to: url, options: .atomic)
            return "\(what) as it was is kept as \(aside.path(percentEncoded: false))."
        } catch {
            return "\(what) could not be replaced by a cleaned one (\(ErrorDetail(error).text))."
        }
    }
}
