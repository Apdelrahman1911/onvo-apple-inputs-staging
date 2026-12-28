import Foundation

/// How much text a post takes. Lengths are counted like the server does it, in UTF-16 units.
enum PostLength {
    /// The same as on the web. The server would take more, but a feed of essays is no feed.
    static let postLimit = 1000
    /// Older texts can be longer than a new post may be, so editing allows what the server does.
    static let editLimit = PostDraft.maxLength
    /// The counter stays away until it matters.
    static let warnsAt = 120

    enum Space: Equatable {
        case plenty
        case left(Int)
        /// Nothing is cut: the person sees what to shorten.
        case over(Int)
    }

    static func space(in text: String, limit: Int) -> Space {
        let left = limit - text.trimmingCharacters(in: .whitespacesAndNewlines).apiLength
        if left < 0 { return .over(-left) }
        return left <= warnsAt ? .left(left) : .plenty
    }
}

/// A game address that was pasted at the end of a text and becomes a card.
struct PastedCard: Equatable {
    let ref: GameRef
    let share: GameShare
    /// The address as it stood in the text, to put it back when there is no such game.
    let address: String
    /// The text without the address.
    let caption: String

    init?(in text: String) {
        // Behind a private link there is no card: the server refuses it, so the address stays.
        guard let found = PastedGame.trailing(in: text), let share = found.game.share,
              let address = text.split(whereSeparator: \.isWhitespace).last else { return nil }
        ref = found.game.ref
        self.share = share
        self.address = String(address)
        caption = found.caption
    }

    /// The card for a change of the text. An address that is typed letter by letter names a
    /// different game with every key, so it only counts after the space that ends it.
    init?(from old: String, to new: String) {
        guard let card = PastedCard(in: new) else { return nil }
        let wasPasted = new.utf16.count - old.utf16.count >= card.address.utf16.count
        guard wasPasted || new.last?.isWhitespace == true else { return nil }
        self = card
    }
}
