/// The spelling rules the play service checks. Asking first gives an error instead of a closed socket.
enum RoomRules {
    static let maxCommandBytes = 16 * 1024
    static let maxSignalBytes = 2048

    /// `/^[a-zA-Z][a-zA-Z0-9_.:-]{0,63}$/`
    static func isEventName(_ name: String) -> Bool {
        matches(name, 1...64) { isAlphanumeric($0) || "_.:-".utf8.contains($0) }
            && name.utf8.first.map { !JSONByte.isDigit($0) && isAlphanumeric($0) } == true
    }

    /// `/^[a-f0-9]{20}$/`, a seat, scope or room issued by the service.
    static func isSeat(_ id: String) -> Bool {
        matches(id, 20...20) { JSONByte.isDigit($0) || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains($0) }
    }

    /// `/^[a-zA-Z0-9_-]{1,64}$/`
    static func isRoomID(_ id: String) -> Bool {
        matches(id, 1...64) { isAlphanumeric($0) || "_-".utf8.contains($0) }
    }

    /// `/^[a-z0-9_-]{1,64}$/`
    static func isGameID(_ id: String) -> Bool {
        isRoomID(id) && !id.utf8.contains(where: isUppercase)
    }

    /// `/^[a-z][a-z0-9_-]{0,31}$/`
    static func isCollection(_ name: String) -> Bool {
        isGameID(name) && name.utf8.count <= 32 && name.utf8.first.map(isLowercase) == true
    }

    static func isAlphanumeric(_ byte: UInt8) -> Bool {
        isLowercase(byte) || isUppercase(byte) || JSONByte.isDigit(byte)
    }

    static func isLowercase(_ byte: UInt8) -> Bool { (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) }
    static func isUppercase(_ byte: UInt8) -> Bool { (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte) }

    private static func matches(_ text: String, _ length: ClosedRange<Int>, _ allowed: (UInt8) -> Bool) -> Bool {
        length.contains(text.utf8.count) && text.utf8.allSatisfy(allowed)
    }
}
