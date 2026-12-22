import Foundation

/// Client-facing typed preferences (`models.ts`). The raw settings payload is
/// untyped; these structs are what the Settings screens bind to.
struct Preferences: Codable, Sendable, Equatable {
    var safety: Safety
    var inbox: Inbox
    var notifications: Notifications

    // Explicit snake_case keys: these sections are coded verbatim (via dedicated
    // plain coders in the Settings layer), NOT through the global key strategy.
    struct Safety: Codable, Sendable, Equatable {
        var allowOnlyRegistered = false
        var profanityFilter = true
        var allowOnlyVerified = false
        var allowOnlyFromCountry = false
        var hideStoriesView = false
        var hideLikes = false
        var allowAnonStories = true
        enum CodingKeys: String, CodingKey {
            case allowOnlyRegistered = "allow_only_registered"
            case profanityFilter = "profanity_filter"
            case allowOnlyVerified = "allow_only_verified"
            case allowOnlyFromCountry = "allow_only_from_country"
            case hideStoriesView = "hide_stories_view"
            case hideLikes = "hide_likes"
            case allowAnonStories = "allow_anon_stories"
        }
        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            allowOnlyRegistered = try c.decodeIfPresent(Bool.self, forKey: .allowOnlyRegistered) ?? false
            profanityFilter = try c.decodeIfPresent(Bool.self, forKey: .profanityFilter) ?? true
            allowOnlyVerified = try c.decodeIfPresent(Bool.self, forKey: .allowOnlyVerified) ?? false
            allowOnlyFromCountry = try c.decodeIfPresent(Bool.self, forKey: .allowOnlyFromCountry) ?? false
            hideStoriesView = try c.decodeIfPresent(Bool.self, forKey: .hideStoriesView) ?? false
            hideLikes = try c.decodeIfPresent(Bool.self, forKey: .hideLikes) ?? false
            allowAnonStories = try c.decodeIfPresent(Bool.self, forKey: .allowAnonStories) ?? true
        }
    }
    struct Inbox: Codable, Sendable, Equatable {
        var allowOnlyFollowing = false
        var stopDrawing = false
        var stopMusic = false
        var stopMovie = false
        var stopAll = false
        enum CodingKeys: String, CodingKey {
            case allowOnlyFollowing = "allow_only_following"
            case stopDrawing = "stop_drawing"
            case stopMusic = "stop_music"
            case stopMovie = "stop_movie"
            case stopAll = "stop_all"
        }
        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            allowOnlyFollowing = try c.decodeIfPresent(Bool.self, forKey: .allowOnlyFollowing) ?? false
            stopDrawing = try c.decodeIfPresent(Bool.self, forKey: .stopDrawing) ?? false
            stopMusic = try c.decodeIfPresent(Bool.self, forKey: .stopMusic) ?? false
            stopMovie = try c.decodeIfPresent(Bool.self, forKey: .stopMovie) ?? false
            stopAll = try c.decodeIfPresent(Bool.self, forKey: .stopAll) ?? false
        }
    }
    struct Notifications: Codable, Sendable, Equatable {
        var notifyNewQuestion = true
        var notifyNewFollower = true
        var notifyNewReply = true
        var notifyNewLike = true
        var notifyRecommendation = true
        var notifyStoryLike = true
        var notifyStoryViews = true
        enum CodingKeys: String, CodingKey {
            case notifyNewQuestion = "notify_new_question"
            case notifyNewFollower = "notify_new_follower"
            case notifyNewReply = "notify_new_reply"
            case notifyNewLike = "notify_new_like"
            case notifyRecommendation = "notify_recommendation"
            case notifyStoryLike = "notify_story_like"
            case notifyStoryViews = "notify_story_views"
        }
        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            notifyNewQuestion = try c.decodeIfPresent(Bool.self, forKey: .notifyNewQuestion) ?? true
            notifyNewFollower = try c.decodeIfPresent(Bool.self, forKey: .notifyNewFollower) ?? true
            notifyNewReply = try c.decodeIfPresent(Bool.self, forKey: .notifyNewReply) ?? true
            notifyNewLike = try c.decodeIfPresent(Bool.self, forKey: .notifyNewLike) ?? true
            notifyRecommendation = try c.decodeIfPresent(Bool.self, forKey: .notifyRecommendation) ?? true
            notifyStoryLike = try c.decodeIfPresent(Bool.self, forKey: .notifyStoryLike) ?? true
            notifyStoryViews = try c.decodeIfPresent(Bool.self, forKey: .notifyStoryViews) ?? true
        }
    }

    static let `default` = Preferences(safety: .init(), inbox: .init(), notifications: .init())

    enum Section: String, Sendable { case safety, inbox, notifications }
}

extension Preferences {
    /// Extract the typed preferences from the raw `SettingsInfo` sections, which
    /// arrive untyped. Each section is re-decoded with a plain coder so its
    /// explicit snake_case keys line up.
    static func from(_ raw: SettingsInfo.RawPreferences?) -> Preferences {
        func decode<T: Decodable>(_ any: AnyCodable?, default def: T) -> T {
            guard let any, let data = try? JSONEncoder().encode(any),
                  let value = try? JSONDecoder().decode(T.self, from: data) else { return def }
            return value
        }
        return Preferences(
            safety: decode(raw?.safety, default: Safety()),
            inbox: decode(raw?.inbox, default: Inbox()),
            notifications: decode(raw?.notifications, default: Notifications())
        )
    }
}
