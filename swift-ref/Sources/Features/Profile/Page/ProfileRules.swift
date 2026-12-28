import Foundation

/// The lists of a profile, in the order of the tab bar.
enum ProfileTab: String, CaseIterable, Hashable, Sendable {
    case posts, games, saved, about

    /// A tab without games says nothing, and saved posts are for their owner only.
    static func shown(isSelf: Bool, games: Int) -> [ProfileTab] {
        allCases.filter { tab in
            switch tab {
            case .posts, .about: true
            case .games: games > 0
            case .saved: isSelf
            }
        }
    }

    init(_ section: AppLink.ProfileSection?) {
        switch section {
        case .games: self = .games
        case .saved: self = .saved
        // An answer in public is a post, and there is no list for answers alone.
        case .posts, .replies, nil: self = .posts
        }
    }
}

/// The art at the top of a profile.
enum ProfileBand: Equatable {
    /// Plain, in the shade of the cards of the app.
    case none
    case game(id: String, title: String, image: String)
    case picture(String)

    static func resolve(_ profile: Profile, games: ProfileGames) -> ProfileBand {
        guard profile.access == .open, profile.status == .active else { return .none }
        switch profile.header {
        case .none: return .none
        case .image: return profile.headerUrl.map(ProfileBand.picture) ?? .none
        case .game:
            guard let game = games.pins.first, let cover = game.images.first else { return .none }
            // The cover. The other images are often taken while playing, with buttons all over them.
            return .game(id: game.id, title: game.title, image: cover)
        }
    }

    /// Below the toolbar. A quiet backdrop for the face, not a picture of its own.
    static func height(width: CGFloat) -> CGFloat { min(max(width * 0.17, 66), 120) }
}

/// The games of one person, with their pinned ones first.
struct ProfileGames: Equatable {
    var shown: [Game] = []
    /// Only the games that are loaded are counted.
    var plays = 0
    /// The newest pin first. Its art is the top of the page.
    var pins: [Game] = []

    /// - Parameter pinned: takes the pinned ones out of a list, in their order.
    init(_ games: [Game], creator: String, pinned: ([Game]) -> [Game]) {
        let own = games.filter { $0.creator.caseInsensitiveCompare(creator) == .orderedSame }
        let first = pinned(own), ids = Set(first.map(\.id))
        pins = first
        shown = first + own.filter { !ids.contains($0.id) }
        plays = own.reduce(0) { $0 + ($1.plays ?? 0) }
    }

    init() {}
}

/// The running stories of one person. A plan can have several of them.
struct ProfileStories: Equatable {
    /// Oldest first. Nil while only the profile says that there is a story.
    let order: [String]?
    /// Where a tap begins: the first one that was not watched, else the oldest.
    let first: String
    let areSeen: Bool

    init?(of person: String, in tray: [Story], known: String?, now: Date = Date()) {
        let own = tray.filter { $0.user.id == person && !$0.hasEnded(at: now) }
            // Stories shared together have the same date. Their IDs count up, and a longer one is newer.
            .sorted { ($0.createdAt, $0.id.count, $0.id) < ($1.createdAt, $1.id.count, $1.id) }
        if let start = own.first(where: { !$0.seen }) ?? own.first {
            (order, first, areSeen) = (own.map(\.id), start.id, own.allSatisfy(\.seen))
        } else if let known {
            (order, first, areSeen) = (nil, known, false)
        } else {
            return nil
        }
    }
}

/// The public address of a profile. Without an @, and never a page of the site itself.
enum ProfileAddress {
    static func url(_ username: String, site: URL) -> URL { site.appendingPathComponent(username) }
}
