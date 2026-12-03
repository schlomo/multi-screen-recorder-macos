import Foundation

/// One entry of one of our files that decodes to nil instead of failing the file when it is damaged, with
/// its `name` when it has one and the `reason` it did not decode, to name it when it is dropped (D95).
struct LossyEntry<Value: Decodable>: Decodable {
    var value: Value?
    var name: String?
    var reason: String?

    private enum CodingKeys: String, CodingKey { case name }

    init(from decoder: any Decoder) {
        let depth = decoder.codingPath.count
        do { value = try Value(from: decoder) } catch { reason = Self.reason(of: error, below: depth) }
        name = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .name)
    }

    /// What was wrong, with the key inside the entry when there is one.
    private static func reason(of error: any Error, below depth: Int) -> String {
        guard let error = error as? DecodingError else { return ErrorDetail(error).text }
        func inEntry(_ context: DecodingError.Context) -> String {
            let key = context.codingPath.dropFirst(depth).last.flatMap { $0.intValue == nil ? $0.stringValue : nil }
            return (key.map { "\($0): " } ?? "") + context.debugDescription
        }
        return switch error {
        case .keyNotFound(let key, _): "\(key.stringValue) is missing"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context): inEntry(context)
        @unknown default: ErrorDetail(error).text
        }
    }
}
