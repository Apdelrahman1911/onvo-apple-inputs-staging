import Foundation

/// Rules for what arrives in text fields.
enum TypedText {
    /// Keeps only digits, whatever was pasted around them, and turns Arabic digits into Latin ones.
    static func digits(in text: String, limit: Int) -> String {
        String(text.compactMap { $0.wholeNumberValue }.filter { $0 < 10 }.map(String.init).joined().prefix(limit))
    }

    /// The text without the line break that the return key just typed, or nil when none was.
    static func beforeReturn(old: String, new: String) -> String? {
        let same = zip(old, new).prefix { $0 == $1 }.count
        let rest = new.dropFirst(same)
        if rest.first?.isNewline == true, rest.dropFirst() == old.dropFirst(same) { return old }
        // Return can also correct the last word. Anything more is a paste or a restored draft,
        // and those must never send themselves.
        guard new.last?.isNewline == true, let last = old.last, !last.isWhitespace,
              abs(new.count - old.count) <= 12 else { return nil }
        let start = old.lastIndex(where: \.isWhitespace).map(old.index(after:)) ?? old.startIndex
        let before = new.dropLast()
        guard before.hasPrefix(old[..<start]), !before.dropFirst(old[..<start].count).contains(where: \.isNewline) else { return nil }
        return String(before)
    }
}
