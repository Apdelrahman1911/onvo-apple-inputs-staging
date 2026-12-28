import Foundation

/// The artwork of a seal next to a name. Raw values are the ones the API sends.
enum BadgeArtwork: String, Codable, CaseIterable, Hashable, Sendable {
    case plus, creator, onvo, arcade, crown, play
    /// The check of a business, in gold. Nobody can pick it.
    case business
    /// The gold crest of somebody who leads a crew.
    case crew
}

/// One seal and what it says about the account. The two differ: a creator picks the artwork,
/// and it still means "verified game creator".
struct BadgeMark: Hashable, Sendable {
    enum Meaning: String, Sendable { case plus, creator, arcade, crown, play, verified, business, crew, affiliate }

    let artwork: BadgeArtwork
    let meaning: Meaning
    /// For `.affiliate`: the business whose logo stands here instead of a seal.
    var business: Affiliation?
}
