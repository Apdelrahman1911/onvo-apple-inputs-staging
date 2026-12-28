/// A parsed JSON value. Objects keep the order of their members.
public enum JSONValue: Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(JSONString)
    case array([JSONValue])
    case object([JSONMember])
}

public struct JSONMember: Sendable, Equatable {
    public let key: JSONString
    public var value: JSONValue

    public init(key: JSONString, value: JSONValue) {
        self.key = key
        self.value = value
    }
}

extension JSONValue {
    /// Reads JSON text as `JSON.parse` does. A repeated name keeps its first place and its last value.
    public init(parsing text: String, maxDepth: Int = 64) throws {
        var text = text
        self = try text.withUTF8 { bytes in
            var scanner = JSONScanner(bytes)
            let value = try Self.read(&scanner, depth: maxDepth)
            try scanner.finish()
            return value
        }
    }

    public init(_ raw: RawJSON, maxDepth: Int = 64) throws {
        try self.init(parsing: raw.text, maxDepth: maxDepth)
    }

    private static func read(_ scanner: inout JSONScanner, depth: Int) throws -> JSONValue {
        scanner.skipWhitespace()
        switch try scanner.peek() {
        case JSONByte.openObject:
            guard depth > 0 else { throw JSONError.tooDeep }
            return .object(try readMembers(&scanner, depth: depth - 1))
        case JSONByte.openArray:
            guard depth > 0 else { throw JSONError.tooDeep }
            return .array(try readElements(&scanner, depth: depth - 1))
        case JSONByte.quote:
            return .string(scanner.string(try scanner.skipString()))
        case UInt8(ascii: "t"):
            try scanner.expect("true")
            return .bool(true)
        case UInt8(ascii: "f"):
            try scanner.expect("false")
            return .bool(false)
        case UInt8(ascii: "n"):
            try scanner.expect("null")
            return .null
        default:
            let range = try scanner.skipNumber()
            return .number(JSONNumber.value(of: scanner.bytes[range]))
        }
    }

    private static func readElements(_ scanner: inout JSONScanner, depth: Int) throws -> [JSONValue] {
        try scanner.expect(JSONByte.openArray)
        scanner.skipWhitespace()
        if scanner.take(JSONByte.closeArray) { return [] }
        var items: [JSONValue] = []
        repeat {
            items.append(try read(&scanner, depth: depth))
            scanner.skipWhitespace()
        } while scanner.take(JSONByte.comma)
        try scanner.expect(JSONByte.closeArray)
        return items
    }

    private static func readMembers(_ scanner: inout JSONScanner, depth: Int) throws -> [JSONMember] {
        try scanner.expect(JSONByte.openObject)
        scanner.skipWhitespace()
        if scanner.take(JSONByte.closeObject) { return [] }
        var members: [JSONMember] = []
        var places: [JSONString: Int] = [:]
        repeat {
            let key = scanner.string(try scanner.readKey())
            let value = try read(&scanner, depth: depth)
            // Small objects, which is nearly all of them, are searched faster than hashed.
            if members.count == 16 {
                for (index, member) in members.enumerated() { places[member.key] = index }
            }
            let known = members.count < 16 ? members.firstIndex { $0.key == key } : places[key]
            if let known {
                members[known].value = value
            } else {
                if members.count >= 16 { places[key] = members.count }
                members.append(JSONMember(key: key, value: value))
            }
            scanner.skipWhitespace()
        } while scanner.take(JSONByte.comma)
        try scanner.expect(JSONByte.closeObject)
        return members
    }
}

extension JSONValue {
    public subscript(_ name: String) -> JSONValue? {
        guard case .object(let members) = self else { return nil }
        let key = JSONString(name)
        return members.first { $0.key == key }?.value
    }

    public var string: String? {
        if case .string(let value) = self { value.value } else { nil }
    }

    public var bool: Bool? {
        if case .bool(let value) = self { value } else { nil }
    }

    public var double: Double? {
        if case .number(let value) = self, value.isFinite { value } else { nil }
    }

    /// A whole number that JavaScript can represent exactly.
    public var int: Int? {
        guard let double, abs(double) <= 9_007_199_254_740_991 else { return nil }
        return Int(exactly: double)
    }

    public var array: [JSONValue]? {
        if case .array(let items) = self { items } else { nil }
    }
}
