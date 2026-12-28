import Foundation

/// The plural forms of a language for whole numbers, after the rules of the Unicode CLDR. A text has
/// the forms its language needs, and `other` stands in for one that is missing.
enum PluralCategory: String, Sendable, CaseIterable {
    case one, two, few, many, other

    init(_ count: Int, language: String) {
        let n = abs(count), tens = n % 100, ones = n % 10
        switch language.prefix(while: { $0 != "-" }) {
        // No forms at all.
        case "id", "ja", "ko", "ms", "th", "vi", "zh": self = .other
        // Zero counts like one.
        case "bn", "fa", "fr", "hi", "pt": self = n <= 1 ? .one : .other
        case "ar":
            switch (n, tens) {
            case (1, _): self = .one
            case (2, _): self = .two
            case (_, 3...10): self = .few
            case (_, 11...99): self = .many
            default: self = .other
            }
        case "cs", "sk": self = n == 1 ? .one : (2...4).contains(n) ? .few : .other
        case "fil": self = [4, 6, 9].contains(ones) ? .other : .one
        case "pl":
            if n == 1 { self = .one } else { self = (2...4).contains(ones) && !(12...14).contains(tens) ? .few : .many }
        case "ro": self = n == 1 ? .one : n == 0 || (1...19).contains(tens) ? .few : .other
        case "ru", "uk":
            if ones == 1, tens != 11 { self = .one } else { self = (2...4).contains(ones) && !(12...14).contains(tens) ? .few : .many }
        default: self = n == 1 ? .one : .other
        }
    }
}
