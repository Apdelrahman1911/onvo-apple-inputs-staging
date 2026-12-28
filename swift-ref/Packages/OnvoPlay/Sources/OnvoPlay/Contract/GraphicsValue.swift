import Foundation

/// One graphics choice. Games compare these values as they are, so a switch stays a JSON
/// boolean and a named quality such as `auto` or `low` stays a JSON string.
public enum GraphicsValue: Sendable, Hashable, Codable {
    case flag(Bool)
    case choice(String)

    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let flag = try? value.decode(Bool.self) {
            self = .flag(flag)
        } else {
            self = .choice(try value.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .flag(let flag): try value.encode(flag)
        case .choice(let name): try value.encode(name)
        }
    }
}

extension GraphicsValue: ExpressibleByBooleanLiteral, ExpressibleByStringLiteral {
    public init(booleanLiteral value: Bool) { self = .flag(value) }
    public init(stringLiteral value: String) { self = .choice(value) }
}
