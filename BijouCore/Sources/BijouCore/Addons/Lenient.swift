/// Decodes a list and drops the items that are broken, so one strange item never costs the whole list.
struct LenientList<Element: Decodable>: Decodable {
    let items: [Element]

    private struct Item: Decodable {
        let value: Element?
        init(from decoder: any Decoder) { value = try? Element(from: decoder) }
    }

    init(from decoder: any Decoder) throws {
        items = try [Item](from: decoder).compactMap(\.value)
    }
}

/// Text that some add-ons send as a number.
struct LenientText: Decodable {
    let value: String

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int.self) {
            value = String(number)
        } else {
            value = try container.decode(String.self)
        }
    }
}

extension KeyedDecodingContainer {
    /// A field that is missing or strange counts as absent.
    func lenient<Value: Decodable>(_ type: Value.Type, _ key: Key) -> Value? {
        try? decodeIfPresent(type, forKey: key)
    }
}
