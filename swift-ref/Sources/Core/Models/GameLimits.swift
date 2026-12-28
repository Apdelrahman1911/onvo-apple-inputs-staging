import Foundation
import OnvoPlay

/// What the API accepts, for counters and buttons in forms. Texts count with `apiLength`.
enum GameLimits {
    // The Store page of a game
    static let title = 72
    static let description = 1000
    static let images = 8
    static let maxGallery = 16
    static let imageBytes = 8 * 1024 * 1024 // Encoding target that fits every plan
    static let seats = 1...16
    /// A game with rooms needs somebody to play with.
    static let onlineCapacity = 2...16
    static let idLength = 63

    // Uploaded game files
    static let files = GameArchive.Limits.files
    static let filePath = GameArchive.Limits.path

    /// How much a build may hold. It depends on how the server takes the files.
    struct Build: Sendable, Hashable {
        /// All files together, unpacked.
        let bytes: Int
        /// A game that is one script.
        let scriptBytes: Int

        /// The files go to the CDN as one encrypted archive.
        static let archive = Build(bytes: GameArchive.Limits.bytes, scriptBytes: GameArchive.Limits.bytes)
        /// Older servers read all files from the request itself.
        static let request = Build(bytes: 8 * 1024 * 1024, scriptBytes: 1_500_000)
    }

    /// An older server closes the connection above this.
    static let requestBytes = 12 * 1024 * 1024

    // Community
    static let comment = 1000
    static let reportReason = 500
    static let stars = 1...5
    static let search = 72

    // Rooms
    static let roomName = 48
    static let roomCode = 4...32
    static let roomCountries = 249
    /// Games in one request for the room directory.
    static let directoryGames = 24

    // Agents
    static let agentLifetime = 60...604_800

    /// Letters, digits, `_` and `-`. Capital letters count.
    static func isRoomCode(_ code: String) -> Bool {
        roomCode.contains(code.utf8.count) && code.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }
}

/// Addresses of games inside ONVO.
enum GameID {
    /// Shared by its creator with a private link, not in the Store.
    static func isLink(_ id: String) -> Bool {
        id.utf8.count == 45 && id.hasPrefix("link_") && id.utf8.dropFirst(5).allSatisfy(isHex)
    }

    static func isRoom(_ id: String) -> Bool { id.utf8.count == 20 && id.utf8.allSatisfy(isHex) }

    static func isValid(_ id: String) -> Bool {
        guard let first = id.utf8.first, id.utf8.count <= GameLimits.idLength, isLowerAlphanumeric(first) else { return false }
        return id.utf8.allSatisfy { isLowerAlphanumeric($0) || $0 == 45 || $0 == 95 }
    }

    /// For a new project only: the title may repeat, change later or have no Latin letters.
    static func new(title: String, suffix: String = randomSuffix()) -> String {
        let plain = title.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars
            .filter { !$0.properties.isDiacritic && $0.properties.generalCategory != .nonspacingMark }
        var slug = ""
        for scalar in plain {
            if scalar.isASCII, isLowerAlphanumeric(UInt8(scalar.value)) {
                slug.unicodeScalars.append(scalar)
            } else if !slug.isEmpty, !slug.hasSuffix("-") {
                slug += "-"
            }
        }
        slug = String(slug.prefix(50))
        if slug.hasSuffix("-") { slug.removeLast() }
        return (slug.isEmpty ? "game" : slug) + "-" + suffix
    }

    static func randomSuffix() -> String {
        (0..<6).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
    }

    private static func isHex(_ byte: UInt8) -> Bool { (48...57).contains(byte) || (97...102).contains(byte) }
    private static func isLowerAlphanumeric(_ byte: UInt8) -> Bool { (48...57).contains(byte) || (97...122).contains(byte) }
}
