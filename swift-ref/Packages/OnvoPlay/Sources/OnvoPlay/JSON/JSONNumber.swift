/// Numbers as JavaScript reads and writes them.
enum JSONNumber {
    /// Appends what `JSON.stringify` writes: the shortest digits that read back as the same
    /// number, `0` for negative zero and `null` for anything that is not finite.
    static func append(_ value: Double, to output: inout [UInt8]) {
        guard value.isFinite else { return output += Array("null".utf8) }
        if value == 0 { return output.append(JSONByte.zero) }
        if abs(value) < 1e15, value == value.rounded(.towardZero) {
            return output += Array(String(Int64(value)).utf8)
        }
        if value < 0 { output.append(JSONByte.minus) }
        let (digits, point) = shortest(abs(value))
        let count = digits.count
        // The layout rules of Number::toString in ECMA-262.
        switch point {
        case count...21 where count <= 21:
            output += digits
            output += repeatElement(JSONByte.zero, count: point - count)
        case 1...21:
            output += digits[..<point]
            output.append(JSONByte.point)
            output += digits[point...]
        case -5...0:
            output += [JSONByte.zero, JSONByte.point]
            output += repeatElement(JSONByte.zero, count: -point)
            output += digits
        default:
            output.append(digits[0])
            if count > 1 {
                output.append(JSONByte.point)
                output += digits[1...]
            }
            let exponent = point - 1
            output += [UInt8(ascii: "e"), exponent < 0 ? JSONByte.minus : JSONByte.plus]
            output += Array(String(abs(exponent)).utf8)
        }
    }

    /// The shortest significant digits and the position of the decimal point: 0.digits × 10^point.
    /// Swift prints the same digits as JavaScript and only places them differently.
    private static func shortest(_ value: Double) -> (digits: [UInt8], point: Int) {
        var digits: [UInt8] = []
        var point: Int?
        var exponent = 0
        var text = Substring(value.description)
        if let mark = text.firstIndex(of: "e") {
            exponent = Int(text[text.index(after: mark)...]) ?? 0
            text = text[..<mark]
        }
        for byte in text.utf8 {
            if byte == JSONByte.point { point = digits.count } else { digits.append(byte) }
        }
        let leading = digits.prefix { $0 == JSONByte.zero }.count
        let position = (point ?? digits.count) - leading + exponent
        digits.removeFirst(leading)
        while digits.last == JSONByte.zero { digits.removeLast() }
        return (digits, position)
    }

    /// The value of text that already follows the JSON number grammar.
    static func value(of text: UnsafeBufferPointer<UInt8>.SubSequence) -> Double {
        // Up to 15 digits and a small power of ten are exact in one division.
        var mantissa: Int64 = 0
        var digits = 0
        var fraction = 0
        var afterPoint = false
        for byte in text.drop(while: { $0 == JSONByte.minus }) {
            if byte == JSONByte.point {
                afterPoint = true
            } else if JSONByte.isDigit(byte), digits < 15 {
                mantissa = mantissa * 10 + Int64(byte - JSONByte.zero)
                digits += 1
                if afterPoint { fraction += 1 }
            } else {
                return Double(String(decoding: text, as: UTF8.self)) ?? .nan
            }
        }
        let value = fraction == 0 ? Double(mantissa) : Double(mantissa) / powersOfTen[fraction]
        return text.first == JSONByte.minus ? -value : value
    }

    private static let powersOfTen: [Double] = [
        1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15,
    ]
}
