import Foundation

/// A name for one room, for guests and for people who hide their account. The rules are those of
/// the service, so that a mistake shows before anything is sent.
public enum RoomNickname {
    public static let maxLength = 24

    /// The name as the service keeps it, or nil when it would be refused.
    public static func cleaned(_ text: String) -> String? {
        guard !text.unicodeScalars.contains(where: isForbidden) else { return nil }
        let name = text.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespaces)
            .split(separator: " ").joined(separator: " ")
        return name.utf16.count <= maxLength && name.unicodeScalars.contains(where: isVisible) ? name : nil
    }

    private static func isForbidden(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .surrogate, .lineSeparator, .paragraphSeparator: true
        // An address could be taken for an account.
        default: scalar == "@"
        }
    }

    /// A letter, a digit or a picture.
    private static func isVisible(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber: true
        default: scalar.properties.isEmoji && !scalar.isASCII
        }
    }
}
