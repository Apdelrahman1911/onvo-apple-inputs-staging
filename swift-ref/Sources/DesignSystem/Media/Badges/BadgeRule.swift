import Foundation

extension BadgeMark {
    /// A seal with its own meaning.
    init(_ artwork: BadgeArtwork) {
        self.init(artwork: artwork, meaning: Meaning(rawValue: artwork.rawValue) ?? .verified)
    }

    static let verified = BadgeMark(artwork: .plus, meaning: .verified)

    /// The seals of an account, in order. The same rule as `AccountBadges` on the web
    /// (`components/dashboard/membership/badge.tsx`):
    ///
    /// 1. The seals the server lists in `badges`.
    /// 2. The seal of the membership. Creators may have picked other artwork for theirs.
    /// 3. An account that is only verified gets the check, without claiming a paid plan.
    /// 4. A business has the check in gold, instead of the ones for a person: Plus and verified.
    /// 5. Somebody who leads a crew has its gold crest first, and it stands for their Creator badge.
    /// 6. The logo of the business or the crew that the person belongs to, always as the last one.
    ///
    /// ONVO has no seal of its own any more: people who work on it belong to its account.
    ///
    /// - Parameters:
    ///   - membership: `membership_badge`, "plus" or "creator".
    ///   - creatorStyle: `creator_badge`, the artwork a creator picked.
    ///   - badges: `badges`. Names from a newer server are skipped.
    ///   - hasPlus: `plus_active`, for responses without `membership_badge`.
    static func marks(membership: String? = nil, creatorStyle: String? = nil, badges: [String] = [],
                      hasPlus: Bool = false, isVerified: Bool = false,
                      isBusiness: Bool = false, affiliation: Affiliation? = nil) -> [BadgeMark] {
        let logo = affiliation.map { [BadgeMark(artwork: .plus, meaning: .affiliate, business: $0)] } ?? []
        let tier = (membership ?? (hasPlus ? "plus" : nil)).flatMap(BadgeArtwork.init(rawValue:))
        let picked = creatorStyle.flatMap(BadgeArtwork.init(rawValue:)).flatMap { [.onvo, .business, .crew].contains($0) ? nil : $0 }
        let leads = !isBusiness && badges.contains(BadgeArtwork.crew.rawValue)
        let own = leads ? nil : tier == .creator ? picked ?? .creator : isBusiness ? nil : tier
        let gold = isBusiness ? [BadgeMark(.business)] : leads ? [BadgeMark(.crew)] : []

        var arts: [BadgeArtwork] = []
        for art in badges.compactMap(BadgeArtwork.init(rawValue:)).filter({ ![.onvo, .business, .crew].contains($0) }) + [own].compactMap({ $0 }) where !arts.contains(art) {
            arts.append(art)
        }
        guard !arts.isEmpty else { return (isVerified && gold.isEmpty ? [.verified] : gold) + logo }
        return gold + arts.map { $0 == own && tier == .creator ? BadgeMark(artwork: $0, meaning: .creator) : BadgeMark($0) } + logo
    }
}
