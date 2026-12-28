import Foundation

/// The server answers with the newest accounts first, so the order is made here.
enum PeopleSearch {
    /// Longer texts are refused.
    static let maxLength = 50
    static let limit = 50

    /// What is sent. The server finds nothing for a name with an @. Empty means: do not ask.
    static func query(_ text: String) -> String {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).drop { $0 == "@" }
        return String(text).trimmed(to: maxLength)
    }

    /// Best match first. Inside a group the order of the server stays.
    static func ranked(_ people: [Author], for query: String, viewer: String?,
                       isFollowed: (Author) -> Bool) -> [Author] {
        let wanted = folded(query)
        return people.filter { $0.id != viewer && !$0.isGuest }
            .enumerated()
            .map { (rank: rank($0.element, wanted, isFollowed: isFollowed), place: $0.offset, person: $0.element) }
            .sorted { ($0.rank, $0.place) < ($1.rank, $1.place) }
            .map(\.person)
    }

    /// For a list that is on the device already.
    static func filtered(_ people: [Author], by text: String) -> [Author] {
        let wanted = folded(query(text))
        guard !wanted.isEmpty else { return people }
        return people.filter { folded($0.username).contains(wanted) || folded($0.name).contains(wanted) }
    }

    private static func rank(_ person: Author, _ wanted: String, isFollowed: (Author) -> Bool) -> Int {
        let username = folded(person.username)
        if username == wanted { return 0 }
        if username.hasPrefix(wanted) { return 1 }
        if isFollowed(person) { return 2 }
        let name = folded(person.name)
        if name.hasPrefix(wanted) { return 3 }
        return name.split(whereSeparator: \.isWhitespace).dropFirst().contains { $0.hasPrefix(wanted) } ? 4 : 5
    }

    /// "José" is found by "jose". The locale is fixed, or a Turkish phone would not match "I" and "i".
    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
    }
}

/// People to follow, without the ones it makes no sense to offer.
enum PeopleSuggestions {
    static func offered(_ people: [Author], viewer: String?, isBlocked: (Author) -> Bool,
                        follow: (Author) -> FollowState) -> [Author] {
        people.filter { $0.id != viewer && !$0.isGuest && !isBlocked($0) && follow($0) == .none }
    }
}
