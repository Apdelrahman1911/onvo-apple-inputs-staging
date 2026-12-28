/// A JavaScript string: UTF-16 that may contain lone surrogates, which a Swift `String` cannot hold.
///
/// It is kept in the escaped form that `JSON.stringify` writes. That form is unique for
/// every string, so equal bytes mean an equal string, and writing it back costs nothing.
public struct JSONString: Sendable, Hashable {
    /// Escaped text without the surrounding quotes.
    let escaped: String

    init(escaped: String) {
        self.escaped = escaped
    }

    public init(_ value: String) {
        // Most strings need no escape at all.
        if value.utf8.allSatisfy({ $0 >= 0x20 && $0 != JSONByte.quote && $0 != JSONByte.backslash }) {
            escaped = value
            return
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(value.utf8.count + 8)
        for byte in value.utf8 { Self.appendEscaped(byte, to: &bytes) }
        escaped = String(decoding: bytes, as: UTF8.self)
    }

    /// The text for display and lookups. A lone surrogate becomes U+FFFD.
    public var value: String {
        guard escaped.utf8.contains(JSONByte.backslash) else { return escaped }
        var units: [UInt16] = []
        var utf16 = escaped.utf16.makeIterator()
        while let unit = utf16.next() {
            guard unit == UInt16(JSONByte.backslash), let code = utf16.next() else {
                units.append(unit)
                continue
            }
            switch UInt8(truncatingIfNeeded: code) {
            case UInt8(ascii: "b"): units.append(0x08)
            case UInt8(ascii: "f"): units.append(0x0C)
            case UInt8(ascii: "n"): units.append(0x0A)
            case UInt8(ascii: "r"): units.append(0x0D)
            case UInt8(ascii: "t"): units.append(0x09)
            case JSONByte.u:
                var value: UInt16 = 0
                for _ in 0..<4 {
                    let digit = utf16.next().flatMap { JSONByte.hexValue(UInt8(truncatingIfNeeded: $0)) }
                    value = value << 4 | (digit ?? 0)
                }
                units.append(value)
            default: units.append(code)
            }
        }
        return String(decoding: units, as: UTF16.self)
    }

    /// `length` as JavaScript counts it.
    public var utf16Count: Int {
        var count = 0
        var skip = 0
        var bytes = escaped.utf8.makeIterator()
        while let byte = bytes.next() {
            if skip > 0 { skip -= 1; continue }
            switch byte {
            case JSONByte.backslash:
                count += 1
                if bytes.next() == JSONByte.u { skip = 4 }
            case 0x80..<0xC0: break
            case 0xF0...: count += 2
            default: count += 1
            }
        }
        return count
    }

    // String equality follows canonical equivalence. JavaScript compares code units.
    public static func == (left: JSONString, right: JSONString) -> Bool {
        left.escaped.utf8.elementsEqual(right.escaped.utf8)
    }

    public func hash(into hasher: inout Hasher) {
        for byte in escaped.utf8 { hasher.combine(byte) }
        hasher.combine(0xFF as UInt8)
    }

    /// Appends one byte of UTF-8 text the way `JSON.stringify` writes it.
    static func appendEscaped(_ byte: UInt8, to output: inout [UInt8]) {
        switch byte {
        case JSONByte.quote, JSONByte.backslash: output += [JSONByte.backslash, byte]
        case 0x08: output += [JSONByte.backslash, UInt8(ascii: "b")]
        case 0x0C: output += [JSONByte.backslash, UInt8(ascii: "f")]
        case 0x0A: output += [JSONByte.backslash, UInt8(ascii: "n")]
        case 0x0D: output += [JSONByte.backslash, UInt8(ascii: "r")]
        case 0x09: output += [JSONByte.backslash, UInt8(ascii: "t")]
        case 0..<0x20: appendUnit(UInt16(byte), to: &output)
        default: output.append(byte)
        }
    }

    /// Appends one UTF-16 unit as `\uXXXX` in lowercase hex.
    static func appendUnit(_ unit: UInt16, to output: inout [UInt8]) {
        output += [JSONByte.backslash, JSONByte.u]
        for shift in [12, 8, 4, 0] as [UInt16] {
            let digit = UInt8(unit >> shift & 0xF)
            output.append(digit < 10 ? JSONByte.zero + digit : UInt8(ascii: "a") + digit - 10)
        }
    }
}
