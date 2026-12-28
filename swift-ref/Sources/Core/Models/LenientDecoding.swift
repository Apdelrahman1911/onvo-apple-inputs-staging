import Foundation

/// The server gains fields and values faster than installed apps are updated. Every optional
/// field is therefore read on its own: a value this build can not read counts as missing,
/// and never costs the whole post, message or list.
extension KeyedDecodingContainer {
    func read<T: Decodable>(_ key: Key, as type: T.Type = T.self) -> T? {
        (try? decodeIfPresent(type, forKey: key)) ?? nil
    }

    func read<T: Decodable>(_ key: Key, or fallback: T) -> T {
        read(key) ?? fallback
    }

    /// Rows that can not be read are left out.
    func readList<T: Decodable>(_ key: Key, of type: T.Type = T.self) -> [T] {
        read(key, as: [Readable<T>].self)?.compactMap(\.value) ?? []
    }

    func readID(_ key: Key) -> String? {
        (try? decodeFlexibleIDIfPresent(forKey: key)) ?? nil
    }

    func readDate(_ key: Key) -> Date? {
        read(key, as: String.self).flatMap(RelativeTime.date(from:))
    }

    /// Text that has something to show.
    func readText(_ key: Key) -> String? {
        read(key, as: String.self).flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// One element of a list that must survive its neighbours.
struct Readable<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? decoder.singleValueContainer().decode(Value.self)
    }
}

extension Readable: Sendable where Value: Sendable {}
