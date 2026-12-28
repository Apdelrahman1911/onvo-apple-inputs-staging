/// The members of one JSON object as source text.
///
/// The whole text is checked once. Values are cut out instead of parsed, so a payload can
/// be passed on exactly as it was sent.
public struct JSONSlices: Sendable {
    private var members: [(key: JSONString, value: RawJSON)] = []

    public init(_ text: String, maxDepth: Int = .max) throws {
        var text = text
        members = try text.withUTF8 { bytes in
            var scanner = JSONScanner(bytes)
            var found: [(key: JSONString, value: RawJSON)] = []
            scanner.skipWhitespace()
            try scanner.expect(JSONByte.openObject)
            scanner.skipWhitespace()
            if !scanner.take(JSONByte.closeObject) {
                repeat {
                    let key = scanner.string(try scanner.readKey())
                    let range = try scanner.skipValue(maxDepth: maxDepth)
                    found.append((key, RawJSON(trusted: scanner.text(range))))
                    scanner.skipWhitespace()
                } while scanner.take(JSONByte.comma)
                try scanner.expect(JSONByte.closeObject)
            }
            try scanner.finish()
            return found
        }
    }

    public init(_ raw: RawJSON) throws {
        try self.init(raw.text)
    }

    /// The last value of that name, as in JavaScript.
    public subscript(_ name: String) -> RawJSON? {
        let key = JSONString(name)
        return members.last { $0.key == key }?.value
    }

    /// The parsed value of a small member. Nil when it is missing or nested too deeply.
    public func value(_ name: String) -> JSONValue? {
        self[name].flatMap { try? JSONValue($0) }
    }

    public func string(_ name: String) -> String? { value(name)?.string }
}

extension RawJSON {
    /// The elements of an array as source text.
    func elements() throws -> [RawJSON] {
        var text = text
        return try text.withUTF8 { bytes in
            var scanner = JSONScanner(bytes)
            var items: [RawJSON] = []
            scanner.skipWhitespace()
            try scanner.expect(JSONByte.openArray)
            scanner.skipWhitespace()
            if !scanner.take(JSONByte.closeArray) {
                repeat {
                    items.append(RawJSON(trusted: scanner.text(try scanner.skipValue())))
                    scanner.skipWhitespace()
                } while scanner.take(JSONByte.comma)
                try scanner.expect(JSONByte.closeArray)
            }
            try scanner.finish()
            return items
        }
    }
}
