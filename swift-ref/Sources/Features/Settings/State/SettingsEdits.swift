import Foundation

/// Changes the server has not confirmed yet. Screens show them on top of what is saved.
struct SettingsEdits: Equatable {
    var safety: [SafetyPreference: Bool] = [:]
    var inbox: [InboxPreference: Bool] = [:]
    var notifications: [NotificationPreference: Bool] = [:]
    var audiences: [String: DirectAudience] = [:]
    var countries: [CountryRule.Channel: CountryRule] = [:]

    func over(_ saved: AccountPreferences) -> AccountPreferences {
        var shown = saved
        for (key, value) in safety { shown.safety[key] = value }
        for (key, value) in inbox { shown.inbox[key] = value }
        if let audience = audiences[DirectAudience.field] { shown.directAudience = audience }
        shown.notifications = over(saved.notifications)
        for (channel, rule) in countries { shown[channel] = rule }
        return shown
    }

    /// A switch that follows another one keeps its value while that one changes.
    func over(_ saved: PreferenceSwitches<NotificationPreference>) -> PreferenceSwitches<NotificationPreference> {
        notifications.reduce(saved) { $0.setting($1.key, to: $1.value) }
    }
}

extension SettingsInfo {
    /// The same settings with a change the server has just taken.
    mutating func save(_ change: (inout RawPreferences) -> Void) {
        var next = preferences ?? RawPreferences()
        change(&next)
        preferences = next
    }
}

extension SettingsInfo.RawPreferences {
    /// An account that never saved a preference.
    init() {
        self.init(language: nil, theme: nil, safety: nil, inbox: nil, notifications: nil,
                  privacyStatus: nil, creatorBadge: nil, og: nil)
    }

    mutating func setSafety(_ key: SafetyPreference, _ value: Bool) {
        self = copy(safety: Self.section(safety, key.rawValue, .bool(value)))
    }

    mutating func setInbox(_ key: InboxPreference, _ value: Bool) {
        self = copy(inbox: Self.section(inbox, key.rawValue, .bool(value)))
    }

    mutating func setDirectAudience(_ audience: DirectAudience) {
        self = copy(inbox: Self.section(inbox, DirectAudience.field, .string(audience.rawValue)))
    }

    mutating func setCountries(_ rule: CountryRule, _ channel: CountryRule.Channel) {
        let value = AnyCodableValue.object([
            "mode": .string(rule.mode.rawValue), "countries": .array(rule.wire.countries.map(AnyCodableValue.string)),
        ])
        self = copy(inbox: Self.section(inbox, channel.rawValue, value))
    }

    mutating func setNotifications(_ switches: PreferenceSwitches<NotificationPreference>) {
        self = copy(notifications: AnyCodable(.object(switches.saved.mapValues(\.value))))
    }

    mutating func setPrivate(_ isPrivate: Bool) { self = copy(privacy: isPrivate ? "private" : "public") }

    /// Keeps the keys this build does not know.
    private static func section(_ saved: AnyCodable?, _ key: String, _ value: AnyCodableValue) -> AnyCodable {
        var fields = saved?.value.object ?? [:]
        fields[key] = value
        return AnyCodable(.object(fields))
    }

    private func copy(safety: AnyCodable? = nil, inbox: AnyCodable? = nil, notifications: AnyCodable? = nil,
                      privacy: String? = nil) -> Self {
        Self(language: language, theme: theme, safety: safety ?? self.safety, inbox: inbox ?? self.inbox,
             notifications: notifications ?? self.notifications, privacyStatus: privacy ?? privacyStatus,
             creatorBadge: creatorBadge, og: og)
    }
}
