/// One entry of one of our files that decodes to nil instead of failing the file when it is damaged, with
/// its `name` when it has one, to name it when it is dropped (D95).
struct LossyEntry<Value: Decodable>: Decodable {
    var value: Value?
    var name: String?

    private enum CodingKeys: String, CodingKey { case name }

    init(from decoder: any Decoder) {
        value = try? Value(from: decoder)
        name = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .name)
    }
}
