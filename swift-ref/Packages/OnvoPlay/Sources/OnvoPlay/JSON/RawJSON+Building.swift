extension RawJSON {
    /// Checks text from an untrusted source and keeps it as it is, without surrounding space.
    /// - Parameters:
    ///   - maxBytes: UTF-8 bytes of the whole text.
    ///   - maxDepth: containers inside each other.
    public init(validating text: String, maxBytes: Int = 1 << 20, maxDepth: Int = 64) throws {
        guard text.utf8.count <= maxBytes else { throw JSONError.tooLarge }
        var copy = text
        self.init(trusted: try copy.withUTF8 { bytes in
            var scanner = JSONScanner(bytes)
            let range = try scanner.skipValue(maxDepth: maxDepth)
            try scanner.finish()
            return range.count == bytes.count ? text : scanner.text(range)
        })
    }

    public init(_ value: String) {
        self = JSONValue.string(JSONString(value)).raw
    }

    public init(_ value: Double) {
        self = JSONValue.number(value).raw
    }

    public init(_ value: Int) {
        self.init(trusted: String(value))
    }

    public init(_ value: Bool) {
        self.init(trusted: value ? "true" : "false")
    }

    /// An object with these members in this order. A nil value leaves its member out,
    /// like `undefined` in `JSON.stringify`.
    public static func object(_ members: [(String, RawJSON?)]) -> RawJSON {
        var text = "{"
        for case (let name, let value?) in members {
            if text.utf8.count > 1 { text += "," }
            text += "\"" + JSONString(name).escaped + "\":" + value.text
        }
        return RawJSON(trusted: text + "}")
    }

    public static func array(_ items: [RawJSON]) -> RawJSON {
        RawJSON(trusted: "[" + items.map(\.text).joined(separator: ",") + "]")
    }
}
