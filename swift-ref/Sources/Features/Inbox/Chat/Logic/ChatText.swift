import Foundation

/// Rules for the words in a chat. The patterns are the web client's, so both clients link the
/// same ones. ICU's `\w` and `\d` accept every script, so the ASCII classes are written out.
enum ChatText {
    private static func pattern(_ text: String) -> NSRegularExpression {
        // The patterns are constants, and a test runs all of them.
        try! NSRegularExpression(pattern: text, options: .caseInsensitive)
    }
    private static let mention = pattern(#"(?<![\p{L}\p{N}_@])@([a-z0-9_]{2,30})(?![\p{L}\p{N}_])"#)
    private static let typing = pattern(#"(?:^|[^\p{L}\p{N}_@])@([a-z0-9_]{0,30})$"#)
    private static let page = try! NSRegularExpression(
        pattern: #"^/(?:[A-Za-z0-9_.-]+(?:/msg/[0-9]+|\?story=[0-9]+|#message)|games/link_[a-f0-9]+)$"#)

    struct Mention: Equatable {
        let range: Range<String.Index>
        let person: ChatMention
    }

    /// Only people the server resolved are links, and only while they are in the chat.
    static func mentions(in text: String, tagged: [ChatMention], present: Set<String>) -> [Mention] {
        guard !tagged.isEmpty else { return [] }
        return names(in: text).compactMap { range, name in
            guard let person = tagged.first(where: { $0.username.lowercased() == name }), present.contains(person.id) else { return nil }
            return Mention(range: range, person: person)
        }
    }

    /// Whom the server will find in a text that is still on its way.
    static func tagged(in text: String, members: [ChatMention]) -> [ChatMention] {
        guard text.contains("@") else { return [] }
        let names = Set(names(in: text).map(\.name))
        return members.filter { names.contains($0.username.lowercased()) }
    }

    private static func names(in text: String) -> [(range: Range<String.Index>, name: String)] {
        mention.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range, in: text).map { ($0, text[$0].dropFirst().lowercased()) }
        }
    }

    // MARK: Writing

    /// The part of a name that is being typed at the end of the text, or nil.
    static func mentionQuery(_ text: String) -> String? {
        guard let match = typing.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return text[range].lowercased()
    }

    /// Puts a chosen name in the place of the letters typed so far.
    static func completing(_ text: String, with username: String) -> String {
        guard let query = mentionQuery(text) else { return text }
        return String(text.dropLast(query.count + 1)) + "@" + username + " "
    }

    /// The text with an "@" that starts a new name.
    static func startingMention(_ text: String) -> String {
        if mentionQuery(text) == "" { return text }
        guard let last = text.last, !last.isWhitespace else { return text + "@" }
        return text + " @"
    }

    /// Cuts at a whole character. Unlike `trimmed`, spaces at the end stay, for a field in use.
    static func clipped(_ text: String, to limit: Int = DirectMessageDraft.maxLength) -> String {
        guard text.apiLength > limit else { return text }
        var length = 0
        return String(text.prefix { character in
            length += character.utf16.count
            return length <= limit
        })
    }

    // MARK: Reading

    /// The page behind a message that is exactly one ONVO address. Chat text comes from
    /// strangers, so every other address stays plain text.
    static func address(_ text: String, site: URL = OnvoConfig.webBaseURL) -> URL? {
        let origin = site.absoluteString
        guard text.hasPrefix(origin + "/"), !text.contains(where: \.isWhitespace) else { return nil }
        let path = String(text.dropFirst(origin.count))
        guard page.firstMatch(in: path, range: NSRange(path.startIndex..., in: path)) != nil else { return nil }
        return URL(string: text)
    }

    /// One to three emoji and nothing else.
    static func isOnlyEmoji(_ text: String) -> Bool {
        (1...3).contains(text.count) && text.allSatisfy { character in
            let scalars = character.unicodeScalars
            guard let first = scalars.first else { return false }
            // Digits and "#" count as emoji too, unless something turns them into a picture.
            return first.properties.isEmojiPresentation || (first.properties.isEmoji && scalars.count > 1)
        }
    }
}

/// What a bubble shows: the words, and a card for a shared or pasted game.
struct ChatContent: Equatable {
    var text: String?
    var card: GameRef?

    init(_ message: ChatMessage) {
        let body = message.body.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
        text = body
        card = message.game
        guard card == nil, let body, let found = PastedGame.trailing(in: body) else { return }
        card = found.game.ref
        text = found.caption.isEmpty ? nil : found.caption
    }
}
