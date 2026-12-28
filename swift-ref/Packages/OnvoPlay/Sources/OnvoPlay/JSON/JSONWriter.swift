extension JSONValue {
    /// The text `JSON.stringify` writes for this value.
    public var raw: RawJSON {
        var output: [UInt8] = []
        append(to: &output)
        return RawJSON(trusted: String(decoding: output, as: UTF8.self))
    }

    /// UTF-8 bytes of `raw`.
    public var encodedCount: Int {
        var output: [UInt8] = []
        append(to: &output)
        return output.count
    }

    func append(to output: inout [UInt8]) {
        switch self {
        case .null: output += "null".utf8
        case .bool(let value): output += (value ? "true" : "false").utf8
        case .number(let value): JSONNumber.append(value, to: &output)
        case .string(let value): value.appendQuoted(to: &output)
        case .array(let items):
            output.append(JSONByte.openArray)
            for (index, item) in items.enumerated() {
                if index > 0 { output.append(JSONByte.comma) }
                item.append(to: &output)
            }
            output.append(JSONByte.closeArray)
        case .object(let members):
            output.append(JSONByte.openObject)
            for (index, member) in members.enumerated() {
                if index > 0 { output.append(JSONByte.comma) }
                member.key.appendQuoted(to: &output)
                output.append(JSONByte.colon)
                member.value.append(to: &output)
            }
            output.append(JSONByte.closeObject)
        }
    }
}

extension JSONString {
    func appendQuoted(to output: inout [UInt8]) {
        output.append(JSONByte.quote)
        output += escaped.utf8
        output.append(JSONByte.quote)
    }
}
