import Foundation

/// A quiet dark color for a game or person without a picture. The same name always gets
/// the same one, on every device and after every start.
enum CoverTone {
    /// Deep greens, blues, reds and browns that white text and lemon buttons sit well on.
    static let palette: [UInt32] = [
        0x1E2A17, 0x14292B, 0x18243A, 0x2E1D1A, 0x33251A, 0x2A2A16, 0x2C1A24, 0x1D2B33, 0x26302A, 0x352018,
    ]

    /// The light that falls on each of them, in the same order.
    static let lights: [UInt32] = [
        0x6FBF2E, 0x1FA3A0, 0x4A7BF0, 0xE2583A, 0xE8963A, 0xB9B52F, 0xD9509A, 0x3F9FCB, 0x5FBF93, 0xF0743A,
    ]

    static func hex(for name: String) -> UInt32 { palette[index(for: name)] }
    static func light(for name: String) -> UInt32 { lights[index(for: name)] }

    private static func index(for name: String) -> Int {
        // FNV-1a. Swift's own hash changes with every start of the app.
        let hash = name.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        return Int(hash % UInt64(palette.count))
    }

    /// The first letter or digit of a name, capitalized. Nil for names made of symbols.
    static func initial(of name: String) -> String? {
        name.first { $0.isLetter || $0.isNumber }.map { $0.uppercased() }
    }
}
