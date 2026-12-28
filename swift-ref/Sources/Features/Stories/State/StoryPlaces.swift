/// How many stories of mine may run at once, and what that means for a new one.
struct StoryPlaces: Equatable, Sendable {
    let live: Int
    /// Nil on servers that give everybody one story a day.
    let limit: Int?
    /// How many days a story of this plan can run. Nil on servers that know only one.
    var days: Int?
    /// The server has not said yet what this plan allows. Then it may still refuse.
    var isUnknown = false

    private var most: Int { max(1, limit ?? 1) }
    var isFull: Bool { !isUnknown && live >= most }
    /// With a single place the new story can take it. Nobody can guess which one of several has to go.
    var replaces: Bool { isFull && most == 1 }
    var hasSeveral: Bool { most > 1 }
    /// How many can be shared now, in one go.
    var free: Int { replaces || isUnknown ? 1 : min(max(0, most - live), NewPhotoStories.most) }
}

extension MembershipStore {
    func storyPlaces(live: Int) -> StoryPlaces {
        let plan = status.value
        return StoryPlaces(live: live, limit: plan?.storyLimit, days: plan?.storyMaxDays, isUnknown: plan == nil && hasPlus)
    }
}
