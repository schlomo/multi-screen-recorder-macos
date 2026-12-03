import Foundation

/// One entry of one of our files that decodes to nil instead of failing the file when it is damaged, with
/// its `name` when it has one and the `reason`, in plain words, it did not decode, to name it when it is dropped (D95).
struct LossyEntry<Value: Decodable>: Decodable {
    var value: Value?
    var name: String?
    /// "its pictureDelay has the wrong type", "it is not a list": what was wrong.
    var reason: String?

    private enum CodingKeys: String, CodingKey { case name }

    init(from decoder: any Decoder) {
        let depth = decoder.codingPath.count
        do { value = try Value(from: decoder) } catch { reason = Self.reason(of: error, below: depth) }
        name = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .name)
    }

    private static func reason(of error: any Error, below depth: Int) -> String {
        guard let error = error as? DecodingError else { return "it cannot be read" }
        /// The key inside the entry, when the problem is in one.
        func key(_ context: DecodingError.Context) -> String? {
            context.codingPath.dropFirst(depth).last.flatMap { $0.intValue == nil ? $0.stringValue : nil }
        }
        switch error {
        case .keyNotFound(let missing, _): return "its \(missing.stringValue) is missing"
        case .typeMismatch(let type, let context):
            if let key = key(context) { return "its \(key) has the wrong type" }
            if type == [Any].self { return "it is not a list" }
            return type == [String: Any].self ? "it is not an object" : "it has the wrong type"
        case .valueNotFound(_, let context):
            return key(context).map { "its \($0) has no value" } ?? "it has no value"
        case .dataCorrupted(let context):
            return key(context).map { "its \($0) is not a value this version knows" } ?? "it is not a value this version knows"
        default: return "it cannot be read"
        }
    }
}

/// The keys of an object whatever they are, to name those a reader does not know.
struct AnyKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}
