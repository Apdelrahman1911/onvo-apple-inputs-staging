import Foundation

enum DirectAudience: String, CaseIterable, Sendable {
    case everyone, followers, following, plus, nobody

    static let field = "dm_audience"

    var titleKey: String { "settings.inbox.dm.\(rawValue)" }
}

/// The preferences of the signed-in account, ready for the settings screens.
struct AccountPreferences: Sendable, Equatable {
    var safety: PreferenceSwitches<SafetyPreference>
    var inbox: PreferenceSwitches<InboxPreference>
    var notifications: PreferenceSwitches<NotificationPreference>
    var isPrivate: Bool
    var language: String?
    var directAudience: DirectAudience
    var directCountries: CountryRule
    var questionCountries: CountryRule
    /// The look of the link card, with ONVO Plus.
    var card: OgPrefs?
    /// The artwork a Creator chose for the badge. Nil shows the standard one.
    var creatorBadge: String?

    init(_ saved: SettingsInfo.RawPreferences?) {
        safety = .init(saved?.safety)
        inbox = .init(saved?.inbox)
        directAudience = inbox.saved[DirectAudience.field]?.value.string.flatMap(DirectAudience.init(rawValue:))
            ?? (inbox[.followersOnly] ? .followers : .everyone)
        notifications = .init(saved?.notifications)
        isPrivate = saved?.privacyStatus == "private"
        language = saved?.language
        card = saved?.og
        creatorBadge = saved?.creatorBadge
        // The one switch from before country rules still counts until a rule is saved.
        let onlyOwnCountry = [saved?.inbox, saved?.safety].contains {
            $0?.value.object?["allow_only_from_country"]?.bool == true
        }
        let standard = CountryRule(mode: onlyOwnCountry ? .same : .all)
        directCountries = CountryRule(saved?.inbox, channel: .direct) ?? standard
        questionCountries = CountryRule(saved?.inbox, channel: .questions) ?? standard
    }

    subscript(channel: CountryRule.Channel) -> CountryRule {
        get { channel == .direct ? directCountries : questionCountries }
        set {
            switch channel {
            case .direct: directCountries = newValue
            case .questions: questionCountries = newValue
            }
        }
    }
}
