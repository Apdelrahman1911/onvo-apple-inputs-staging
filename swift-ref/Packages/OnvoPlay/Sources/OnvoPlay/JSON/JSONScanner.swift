/// Walks JSON text without building values. Everything it passes over is fully checked,
/// so a slice between two positions is valid JSON.
struct JSONScanner {
    let bytes: UnsafeBufferPointer<UInt8>
    private(set) var position = 0

    init(_ bytes: UnsafeBufferPointer<UInt8>) {
        self.bytes = bytes
    }

    // MARK: Tokens

    mutating func skipWhitespace() {
        while position < bytes.count {
            switch bytes[position] {
            case 0x20, 0x0A, 0x0D, 0x09: position += 1
            default: return
            }
        }
    }

    func peek() throws -> UInt8 {
        guard position < bytes.count else { throw JSONError.invalid }
        return bytes[position]
    }

    /// Takes the byte when it is next.
    mutating func take(_ byte: UInt8) -> Bool {
        guard position < bytes.count, bytes[position] == byte else { return false }
        position += 1
        return true
    }

    mutating func expect(_ byte: UInt8) throws {
        guard take(byte) else { throw JSONError.invalid }
    }

    mutating func expect(_ literal: StaticString) throws {
        for index in 0..<literal.utf8CodeUnitCount { try expect(literal.utf8Start[index]) }
    }

    mutating func finish() throws {
        skipWhitespace()
        guard position == bytes.count else { throw JSONError.invalid }
    }

    func text(_ range: Range<Int>) -> String {
        String(decoding: bytes[range], as: UTF8.self)
    }

    // MARK: Numbers and strings

    /// Returns where the number is.
    mutating func skipNumber() throws -> Range<Int> {
        let start = position
        _ = take(JSONByte.minus)
        if !take(JSONByte.zero) { try skipDigits() }
        if take(JSONByte.point) { try skipDigits() }
        if take(UInt8(ascii: "e")) || take(UInt8(ascii: "E")) {
            if !take(JSONByte.minus) { _ = take(JSONByte.plus) }
            try skipDigits()
        }
        return start..<position
    }

    private mutating func skipDigits() throws {
        let start = position
        while position < bytes.count, JSONByte.isDigit(bytes[position]) { position += 1 }
        guard position > start else { throw JSONError.invalid }
    }

    /// Returns where the content between the quotes is and whether it has escapes.
    mutating func skipString() throws -> (content: Range<Int>, escapes: Bool) {
        try expect(JSONByte.quote)
        let start = position
        var escapes = false
        while true {
            let byte = try peek()
            position += 1
            switch byte {
            case JSONByte.quote: return (start..<position - 1, escapes)
            case JSONByte.backslash:
                escapes = true
                try skipEscape()
            case 0..<0x20: throw JSONError.invalid
            default: break
            }
        }
    }

    private mutating func skipEscape() throws {
        let code = try peek()
        position += 1
        switch code {
        case JSONByte.quote, JSONByte.backslash, UInt8(ascii: "/"), UInt8(ascii: "b"), UInt8(ascii: "f"),
             UInt8(ascii: "n"), UInt8(ascii: "r"), UInt8(ascii: "t"):
            break
        case JSONByte.u:
            for _ in 0..<4 {
                guard JSONByte.hexValue(try peek()) != nil else { throw JSONError.invalid }
                position += 1
            }
        default: throw JSONError.invalid
        }
    }

    /// Rewrites checked escapes the way `JSON.stringify` would write the same string.
    private func canonical(_ range: Range<Int>) -> String {
        var output: [UInt8] = []
        output.reserveCapacity(range.count)
        var index = range.lowerBound
        while index < range.upperBound {
            guard bytes[index] == JSONByte.backslash else {
                output.append(bytes[index])
                index += 1
                continue
            }
            let code = bytes[index + 1]
            guard code == JSONByte.u else {
                let plain: UInt8 = switch code {
                case UInt8(ascii: "b"): 0x08
                case UInt8(ascii: "f"): 0x0C
                case UInt8(ascii: "n"): 0x0A
                case UInt8(ascii: "r"): 0x0D
                case UInt8(ascii: "t"): 0x09
                default: code
                }
                JSONString.appendEscaped(plain, to: &output)
                index += 2
                continue
            }
            let unit = hexUnit(at: index + 2)
            index += 6
            if UTF16.isLeadSurrogate(unit), index + 6 <= range.upperBound,
               bytes[index] == JSONByte.backslash, bytes[index + 1] == JSONByte.u {
                let trail = hexUnit(at: index + 2)
                if UTF16.isTrailSurrogate(trail) {
                    output += UTF8.encode(UTF16.decode(UTF16.EncodedScalar([unit, trail])))!
                    index += 6
                    continue
                }
            }
            if let scalar = Unicode.Scalar(unit) {
                for byte in UTF8.encode(scalar)! { JSONString.appendEscaped(byte, to: &output) }
            } else {
                JSONString.appendUnit(unit, to: &output)
            }
        }
        return String(decoding: output, as: UTF8.self)
    }

    private func hexUnit(at index: Int) -> UInt16 {
        bytes[index..<index + 4].reduce(0) { $0 << 4 | (JSONByte.hexValue($1) ?? 0) }
    }

    // MARK: Values

    /// Passes over one value and returns its place. It keeps its own stack, so another
    /// player's deeply nested payload can neither overflow ours nor end the connection.
    mutating func skipValue(maxDepth: Int = .max) throws -> Range<Int> {
        skipWhitespace()
        let start = position
        var open: [UInt8] = []
        while true {
            skipWhitespace()
            let byte = try peek()
            if byte == JSONByte.openObject || byte == JSONByte.openArray {
                guard open.count < maxDepth else { throw JSONError.tooDeep }
                position += 1
                let closing = byte == JSONByte.openObject ? JSONByte.closeObject : JSONByte.closeArray
                skipWhitespace()
                if !take(closing) {
                    open.append(closing)
                    if closing == JSONByte.closeObject { _ = try readKey() }
                    continue
                }
            } else {
                try skipScalar()
            }
            // A value ended. Close containers until one of them goes on.
            while let closing = open.last {
                skipWhitespace()
                if take(JSONByte.comma) {
                    if closing == JSONByte.closeObject { _ = try readKey() }
                    break
                }
                try expect(closing)
                open.removeLast()
            }
            if open.isEmpty { return start..<position }
        }
    }

    /// Takes a member name and its colon.
    mutating func readKey() throws -> (content: Range<Int>, escapes: Bool) {
        skipWhitespace()
        let key = try skipString()
        skipWhitespace()
        try expect(JSONByte.colon)
        return key
    }

    /// The name found by `readKey`.
    func string(_ found: (content: Range<Int>, escapes: Bool)) -> JSONString {
        JSONString(escaped: found.escapes ? canonical(found.content) : text(found.content))
    }

    private mutating func skipScalar() throws {
        switch try peek() {
        case JSONByte.quote: _ = try skipString()
        case UInt8(ascii: "t"): try expect("true")
        case UInt8(ascii: "f"): try expect("false")
        case UInt8(ascii: "n"): try expect("null")
        default: _ = try skipNumber()
        }
    }
}
