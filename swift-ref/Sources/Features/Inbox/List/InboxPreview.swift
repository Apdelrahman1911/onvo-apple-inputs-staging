import Foundation

extension Message {
    /// Never derive a name from a moderation token or from the sender's profile.
    var inboxLabel: String? {
        guard isAnonymous, sentStatus == nil, let senderLabel, senderLabel.utf8.count == 7,
              senderLabel.first == "#", senderLabel.dropFirst().allSatisfy({ $0.isHexDigit }) else { return nil }
        return senderLabel
    }

    func inboxName(_ anonymous: String) -> String {
        guard let label = inboxLabel else { return anonymous }
        return anonymous + " " + OnvoFormat.leftToRight(label)
    }
}

/// The second line of a row, before it becomes words.
struct InboxPreview: Equatable, Sendable {
    enum Line: Equatable, Sendable {
        case text(String)
        case game(GameShareKind, title: String?)
        /// Something this app does not open.
        case attachment
        /// The message was taken back.
        case removed
        /// A question that may be harmful. Its text must not leave this type.
        case hidden
        /// A group in which nobody has written yet.
        case members(Int)
    }

    /// Who wrote it, when the row has to say so.
    enum Voice: Equatable, Sendable { case none, own, named(String) }

    let voice: Voice
    let line: Line

    /// - Parameters:
    ///   - me: the account ID of the viewer.
    ///   - isShare: in the list of shared games the game matters more than the words around it.
    init(_ content: InboxEntry.Content, me: String?, isShare: Bool = false) {
        switch content {
        case .direct(let chat):
            let message = chat.lastMessage
            line = Self.line(message, isShare: isShare)
            voice = line != .removed && message.senderId != chat.peer.id ? .own : .none
        case .group(let chat):
            guard let message = chat.lastMessage else {
                (line, voice) = (.members(chat.count), .none)
                return
            }
            line = Self.line(message, isShare: isShare)
            voice = line == .removed ? .none : message.senderId == me ? .own : chat.sender.map(Voice.named) ?? .none
        case .question(let message):
            (line, voice) = (message.flagged ? .hidden : Self.line(message.body), .none)
        case .sent(let message):
            (line, voice) = (Self.line(message.body), .none)
        }
    }

    private static func line(_ message: ChatMessage, isShare: Bool) -> Line {
        if message.removed { return .removed }
        let text = oneLine(message.body)
        if let game = message.game, isShare || text.isEmpty || standardCaptions.contains(text) {
            return .game(game.kind, title: game.title)
        }
        // Under the chip of the game its name is said already.
        if let tag = message.tag, !isShare { return .text(tag.title + " · " + text) }
        return text.isEmpty ? .attachment : .text(text)
    }

    private static func line(_ body: String?) -> Line {
        let text = oneLine(body)
        return text.isEmpty ? .attachment : .text(text)
    }

    private static func oneLine(_ text: String?) -> String {
        (text ?? "").split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    /// What the apps write under a shared game when the sender adds nothing. The words are in
    /// the language of the sender, so both languages count, whatever this app speaks.
    static let standardCaptions: Set<String> = [
        "Try this game", "Let’s play together", "Join my room",
        "جرّب هذه اللعبة", "لنلعب معًا", "انضم إلى غرفتي",
    ]
}

/// Finds rows by name, username, words and game.
enum InboxSearch {
    static func matches(_ entry: InboxEntry, _ query: String, anonymousName: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        return texts(entry, anonymousName: anonymousName).contains {
            $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) != nil
        }
    }

    private static func texts(_ entry: InboxEntry, anonymousName: String) -> [String] {
        switch entry.content {
        case .direct(let chat):
            return names(chat.peer) + words(chat.lastMessage)
        case .group(let chat):
            return [chat.name] + (chat.lastMessage.map(words) ?? [])
        case .question(let message):
            let name = message.isAnonymous ? [anonymousName, message.inboxLabel ?? ""] : message.author.map(names) ?? []
            // A hidden question can not be found by the words it hides.
            return name + (message.flagged ? [] : [message.body ?? ""])
        case .sent(let message):
            return (message.author.map(names) ?? []) + [message.body ?? ""]
        }
    }

    private static func names(_ author: Author) -> [String] { [author.name, "@" + author.username] }

    private static func words(_ message: ChatMessage) -> [String] {
        message.removed ? [] : [message.body ?? "", message.game?.title ?? ""]
    }
}
