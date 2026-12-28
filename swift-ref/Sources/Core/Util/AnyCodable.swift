import Foundation

/// A type-erased `Codable` value for the API's `unknown`/free-form fields
/// (`Message.media`, raw `SettingsInfo.RawPreferences`).
/// Decodes any JSON value and re-encodes it losslessly; callers reach in via
/// the typed accessors when they know the shape.
struct AnyCodable: Codable, Equatable, Sendable {
    let value: AnyCodableValue

    init(_ value: AnyCodableValue) { self.value = value }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = .null
        } else if let bool = try? container.decode(Bool.self) {
            value = .bool(bool)
        } else if let int = try? container.decode(Int.self) {
            value = .int(int)
        } else if let double = try? container.decode(Double.self) {
            value = .double(double)
        } else if let string = try? container.decode(String.self) {
            value = .string(string)
        } else if let array = try? container.decode([AnyCodable].self) {
            value = .array(array.map(\.value))
        } else if let object = try? container.decode([String: AnyCodable].self) {
            value = .object(object.mapValues(\.value))
        } else {
            value = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case .null: try container.encodeNil()
        case .bool(let b): try container.encode(b)
        case .int(let i): try container.encode(i)
        case .double(let d): try container.encode(d)
        case .string(let s): try container.encode(s)
        case .array(let a): try container.encode(a.map(AnyCodable.init))
        case .object(let o): try container.encode(o.mapValues(AnyCodable.init))
        }
    }
}

indirect enum AnyCodableValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([AnyCodableValue])
    case object([String: AnyCodableValue])

    var string: String? { if case .string(let s) = self { return s }; return nil }
    var bool: Bool? { if case .bool(let b) = self { return b }; return nil }
    var int: Int? {
        switch self {
        case .int(let i): return i
        case .double(let d): return Int(exactly: d.rounded(.towardZero))
        default: return nil
        }
    }
    var object: [String: AnyCodableValue]? { if case .object(let o) = self { return o }; return nil }
    var array: [AnyCodableValue]? { if case .array(let a) = self { return a }; return nil }
}
