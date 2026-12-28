/// What a document may look like, on the device, in the account and in a room.
/// Mirrors packages/onvo/src/storage.ts.
enum DocumentRules {
    static let maxKeys = 64
    static let maxDocumentBytes = 128 * 1024
    /// All documents of one player in one game. The service allows a room collection more.
    static let maxBucketBytes = 256 * 1024
    static let maxDepth = 32

    /// `/^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/`
    static func check(key: String) throws {
        let bytes = key.utf8
        guard (1...64).contains(bytes.count), RoomRules.isAlphanumeric(bytes.first!),
              bytes.allSatisfy({ RoomRules.isAlphanumeric($0) || "_.-".utf8.contains($0) })
        else { throw PlayError.validationFailed }
    }

    /// A lowercase UUID.
    static func check(revision: String) throws {
        let bytes = Array(revision.utf8)
        guard bytes.count == 36 else { throw PlayError.validationFailed }
        for (index, byte) in bytes.enumerated() {
            let isDash = [8, 13, 18, 23].contains(index)
            guard isDash ? byte == JSONByte.minus : JSONByte.hexValue(byte) != nil && !RoomRules.isUppercase(byte)
            else { throw PlayError.validationFailed }
        }
    }

    /// The size of a value as the service counts it. Throws `validation_failed` above the limits.
    static func bytes(of value: RawJSON) throws -> Int {
        // Values may be 32 levels below the top, so a scalar can sit inside 32 containers
        // and an empty container one deeper.
        guard let parsed = try? JSONValue(value, maxDepth: maxDepth + 1), isAllowed(parsed, depth: 0)
        else { throw PlayError.validationFailed }
        let count = parsed.encodedCount
        guard count <= maxDocumentBytes else { throw PlayError.validationFailed }
        return count
    }

    private static func isAllowed(_ value: JSONValue, depth: Int) -> Bool {
        guard depth <= maxDepth else { return false }
        return switch value {
        case .number(let number): number.isFinite
        case .array(let items): items.allSatisfy { isAllowed($0, depth: depth + 1) }
        case .object(let members): members.allSatisfy { isAllowed($0.value, depth: depth + 1) }
        default: true
        }
    }
}
