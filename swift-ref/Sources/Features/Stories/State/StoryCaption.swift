import Foundation

/// The words of a story, without the address of a game at their end. A photo carries its game
/// that way, because a story can only hold one of the two.
struct StoryCaption: Equatable, Sendable {
    /// What people read.
    let text: String
    /// The address exactly as it was written, to put it back after an edit.
    let link: String?
    let game: GameRef?

    init(_ caption: String?, site: URL = OnvoConfig.webBaseURL) {
        let whole = (caption ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let found = PastedGame.trailing(in: whole, site: site) {
            text = found.caption
            link = whole.split(whereSeparator: \.isWhitespace).last.map(String.init)
            game = found.game.ref
        } else {
            (text, link, game) = (whole, nil, nil)
        }
    }

    /// Units that are left for the text next to an address, which goes on a line of its own.
    static func room(besides link: String?) -> Int {
        max(0, NewStory.maxCaption - (link.map { $0.apiLength + 1 } ?? 0))
    }

    /// Below zero there are too many words.
    static func left(for text: String, besides link: String?) -> Int {
        room(besides: link) - text.trimmingCharacters(in: .whitespacesAndNewlines).apiLength
    }

    /// Nil when there is nothing to say, because the server wants no empty caption.
    static func joined(_ text: String, link: String?) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let whole = [text, link ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
        return whole.isEmpty ? nil : whole
    }
}

extension Story {
    /// The game of the story, attached or as an address in the caption.
    var anyGame: GameRef? { game ?? words.game }

    /// The caption as it is shown. A story with an attached game keeps every address in it.
    var words: StoryCaption { game == nil ? StoryCaption(caption) : StoryCaption(text: caption ?? "") }

    /// For everyone the picture leads to: `onvo.me/ava?story=5`.
    func link(site: URL = OnvoConfig.webBaseURL) -> URL {
        site.appendingPathComponent(user.username).appending(queryItems: [URLQueryItem(name: "story", value: id)])
    }
}

private extension StoryCaption {
    init(text: String) {
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        link = nil
        game = nil
    }
}
