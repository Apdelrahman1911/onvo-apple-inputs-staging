import Foundation

/// What can be checked on the device, so that a typing mistake does not use up one of the
/// few requests the server allows per minute.
enum AuthRules {
    static let nameLimit = 60
    static let minimumPassword = 8

    /// A username, an email or a phone number the way the server knows it: without white space,
    /// without the @ of a handle, and a phone number without its spaces.
    static func identifier(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let phone = phone(text) { return phone }
        return text.hasPrefix("@") ? String(text.dropFirst()) : text
    }

    /// Nil when there is anything in it that no phone number has.
    static func phone(_ text: String) -> String? {
        var number = ""
        for character in text where !" -.()\u{00A0}".contains(character) {
            if character == "+", number.isEmpty {
                number = "+"
            } else if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                number += String(digit)
            } else {
                return nil
            }
        }
        return (6...20).contains(number.filter { $0 != "+" }.count) ? number : nil
    }

    static func isEmail(_ text: String) -> Bool {
        text.count <= 254 && text.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+\z"#, options: .regularExpression) != nil
    }

    static func isNewPassword(_ text: String) -> Bool { text.apiLength >= minimumPassword }

    /// Nil for an empty name, because the server refuses one.
    static func name(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// "29:05", for the time a code still works.
    static func clock(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
    }
}

/// The code in a mail about a forgotten password. It has eight characters that can not be
/// mistaken for each other, so there is no I, L, O, 0 or 1.
enum RecoveryCode {
    static let length = 8
    private static let alphabet = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    static func clean(_ text: String) -> String {
        // Arabic keyboards type their own digits.
        let latin = text.map { character in character.wholeNumberValue.map(String.init) ?? String(character) }.joined()
        return String(latin.uppercased().filter(alphabet.contains).prefix(length))
    }

    /// In two halves, which is how people read it. Only for the screen.
    static func grouped(_ code: String) -> String {
        let code = clean(code)
        return code.count > length / 2 ? code.prefix(length / 2) + " " + code.dropFirst(length / 2) : code
    }
}
