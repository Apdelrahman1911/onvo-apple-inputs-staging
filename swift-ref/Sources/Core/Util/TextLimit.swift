import Foundation

/// Text limits of the API count UTF-16 units, like JavaScript does. An emoji is two or more.
extension String {
    var apiLength: Int { utf16.count }

    /// Without outer white space, and cut at a whole character when it is too long.
    func trimmed(to limit: Int) -> String {
        let text = trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.apiLength > limit else { return text }
        var length = 0
        return String(text.prefix { character in
            length += character.utf16.count
            return length <= limit
        })
    }

    /// There is something to send, and it fits.
    func fits(_ limit: Int) -> Bool {
        let text = trimmingCharacters(in: .whitespacesAndNewlines)
        return !text.isEmpty && text.apiLength <= limit
    }
}
