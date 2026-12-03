import Foundation

/// A file of ours that cannot be read at all is renamed beside itself, never deleted, and the program starts
/// fresh (D95).
public enum UnreadableFile {
    public static let timestampFormat = "yyyy-MM-dd-HHmmss"

    /// Renames `url` to `<name>.unreadable-<date>-<time>` in its folder; the new location.
    @discardableResult
    public static func setAside(_ url: URL, at date: Date = Date()) throws -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = timestampFormat
        let aside = url.deletingLastPathComponent()
            .appending(path: "\(url.lastPathComponent).unreadable-\(formatter.string(from: date))")
        try FileManager.default.moveItem(at: url, to: aside)
        return aside
    }

    /// Sets `url` aside; the end of a sentence about it, in plain words: where it went, or why it stayed.
    public static func setAsideSaying(_ url: URL) -> String {
        do { return "was set aside as \(try setAside(url).path(percentEncoded: false))" } catch {
            return "could not be set aside either (\(ErrorDetail(error).text))"
        }
    }
}
