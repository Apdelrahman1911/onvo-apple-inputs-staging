extension Author {
    /// The seals next to this person's name.
    var badgeMarks: [BadgeMark] {
        BadgeMark.marks(membership: membershipBadge, creatorStyle: creatorBadge, badges: badges, isVerified: isVerified,
                        isBusiness: isBusiness, affiliation: affiliation)
    }
}

extension AccountMarks {
    var badgeMarks: [BadgeMark] {
        BadgeMark.marks(membership: membershipBadge, creatorStyle: creatorBadge, badges: badges, isBusiness: isBusiness, affiliation: affiliation)
    }
}

extension GameCreator {
    /// The seals next to the name of the person who made a game.
    var badgeMarks: [BadgeMark] {
        BadgeMark.marks(membership: membershipBadge, creatorStyle: creatorBadge, badges: badges, isVerified: isVerified,
                        isBusiness: isBusiness, affiliation: affiliation)
    }
}
