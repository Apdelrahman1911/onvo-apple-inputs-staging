import Foundation

/// A switch in one section of the preferences. The raw value is the wire key.
protocol PreferenceKey: RawRepresentable, CaseIterable, Hashable, Sendable where RawValue == String {
    static var section: String { get }
    /// What the server assumes for an account that never saved it.
    var defaultValue: Bool { get }
    /// The switch that decides this one until it is saved for the first time.
    var follows: Self? { get }
}

extension PreferenceKey {
    var follows: Self? { nil }
}

enum SafetyPreference: String, PreferenceKey {
    static let section = "safety"

    case registeredOnly = "allow_only_registered"
    case verifiedOnly = "allow_only_verified"
    case profanityFilter = "profanity_filter"
    case hideStoryViews = "hide_stories_view"
    case hideLikes = "hide_likes"
    case storiesForGuests = "allow_anon_stories"

    var defaultValue: Bool { self == .profanityFilter || self == .storiesForGuests }
}

enum InboxPreference: String, PreferenceKey {
    static let section = "inbox"

    case followersOnly = "dm_followers_only"
    case followingOnly = "allow_only_following"
    case stopAnonymous = "stop_anonymous"
    case plusOnly = "allow_only_plus"
    case paused = "stop_all"
    case noDrawings = "stop_drawing"
    case noMusic = "stop_music"
    case noMovies = "stop_movie"

    var defaultValue: Bool { false }
}

enum NotificationPreference: String, PreferenceKey {
    static let section = "notifications"

    case messages = "notify_new_question"
    case replies = "notify_new_reply"
    case likes = "notify_new_like"
    case followers = "notify_new_follower"
    case recommendations = "notify_recommendation"
    case gameComments = "notify_game_comment"
    case roomReady = "notify_room_ready"
    case storyLikes = "notify_story_like"
    case storyViews = "notify_story_views"
    case storyComments = "notify_story_comment"

    var defaultValue: Bool { true }
    /// Accounts from before games used the reply switch for these two.
    var follows: Self? { self == .gameComments || self == .roomReady ? .replies : nil }
}

/// One section of switches. It keeps every key the server sent, also those this build does
/// not know, because a server from before December 2026 replaces the notifications as a whole.
struct PreferenceSwitches<Key: PreferenceKey>: Encodable, Sendable, Equatable {
    private(set) var saved: [String: AnyCodable]

    init(_ section: AnyCodable? = nil) {
        saved = section?.value.object?.mapValues(AnyCodable.init) ?? [:]
    }

    subscript(key: Key) -> Bool {
        get { saved[key.rawValue]?.value.bool ?? key.follows.map { self[$0] } ?? key.defaultValue }
        set { saved[key.rawValue] = AnyCodable(.bool(newValue)) }
    }

    /// Everything as it is on screen, with one change. A switch that follows another one keeps
    /// its value when the other one changes.
    func setting(_ key: Key, to value: Bool) -> Self {
        var next = self
        for other in Key.allCases { next[other] = self[other] }
        next[key] = value
        return next
    }

    func encode(to encoder: Encoder) throws { try saved.encode(to: encoder) }
}
