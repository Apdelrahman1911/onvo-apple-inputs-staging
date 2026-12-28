import Foundation

extension KeyedDecodingContainer {
    /// Decode an identifier that may arrive as a JSON string OR number, always
    /// returning a `String`. The API stores ids as strings client-side but some
    /// payloads serialize them numerically.
    func decodeFlexibleID(forKey key: Key) throws -> String {
        if let s = try? decode(String.self, forKey: key) { return s }
        if let i = try? decode(Int.self, forKey: key) { return String(i) }
        if let d = try? decode(Double.self, forKey: key) { return Int(exactly: d.rounded()).map(String.init) ?? String(d) }
        // Surface a clear error if the key is genuinely missing.
        return try decode(String.self, forKey: key)
    }

    /// Same, but tolerant of absence/null → nil.
    func decodeFlexibleIDIfPresent(forKey key: Key) throws -> String? {
        guard contains(key) else { return nil }
        if let s = try? decode(String.self, forKey: key) { return s }
        if let i = try? decode(Int.self, forKey: key) { return String(i) }
        if let d = try? decode(Double.self, forKey: key) { return Int(exactly: d.rounded()).map(String.init) ?? String(d) }
        return nil // present but null
    }
}
