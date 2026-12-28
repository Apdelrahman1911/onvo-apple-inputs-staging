import Foundation

/// The account, its preferences and its safety.
struct SettingsAPI: Sendable {
    let client: APIClient

    typealias LinkInput = ProfileLinkInput

    func get() async throws -> SettingsInfo { try await client.request(.get("settings")) }

    /// Only the personal details editor reads a birth date. Always online and never cached.
    func personalDetails() async throws -> SettingsInfo.User {
        let info: SettingsInfo = try await client.fresh(.get("settings", query: ["include_birth_date": "true"]))
        return info.user
    }

    // MARK: Account

    func checkUsername(_ username: String) async throws -> Bool {
        let answer: AvailableResponse = try await client.request(.get("settings/username/check", query: ["username": username]))
        return answer.available
    }

    func setUsername(_ username: String) async throws { try await post("settings/username", ["username": username]) }
    func setEmail(_ email: String) async throws { try await post("settings/email", ["email": email]) }
    func setPhone(_ phone: String) async throws { try await post("settings/phone", ["phone": phone]) }
    /// The app offers "male", "female" and "other". The server takes any text up to 40 characters,
    /// and an empty one clears it.
    func setGender(_ gender: String) async throws { try await post("settings/gender", ["gender": gender]) }

    enum AccountAction: String, Encodable, Sendable { case delete, deactivate }

    func deleteAccount(action: AccountAction) async throws { try await post("settings/account/delete", ["action": action]) }

    // MARK: Profile

    /// Changes only the fields that are set.
    func update(_ changes: ProfileUpdate) async throws { try await post("settings/profile", changes) }

    /// Replaces all links. The server skips the ones it does not take and still answers with success.
    func setLinks(_ links: [LinkInput]) async throws {
        try await post("settings/links", ["links": Array(links.prefix(ProfileLink.maxCount))])
    }

    /// The artwork of a Creator's badge. 403 without that plan.
    func setCreatorBadge(_ badge: String) async throws {
        try await client.send(.put("settings/creator-badge", body: ["badge": badge]))
    }

    /// The look of the link card, with ONVO Plus. Nil goes back to the standard look.
    @discardableResult
    func setOg(accent: String?, tagline: String?) async throws -> OgPrefs? {
        let answer: OgResponse = try await client.request(.put("settings/og", body: OgPrefs(accent: accent, tagline: tagline)))
        return answer.og
    }

    // MARK: Preferences

    func set(_ key: SafetyPreference, to value: Bool) async throws {
        try await setPreference(SafetyPreference.section, [key.rawValue: value])
    }

    func set(_ key: InboxPreference, to value: Bool) async throws {
        try await setPreference(InboxPreference.section, [key.rawValue: value])
    }

    /// Always the whole section. Newer servers merge it, older ones replace it and would lose a
    /// missing switch.
    func set(_ notifications: PreferenceSwitches<NotificationPreference>) async throws {
        try await setPreference(NotificationPreference.section, notifications)
    }

    func setDirectAudience(_ audience: DirectAudience) async throws {
        try await setPreference(InboxPreference.section, [DirectAudience.field: audience.rawValue])
    }

    func set(_ rule: CountryRule, for channel: CountryRule.Channel) async throws {
        try await setPreference(InboxPreference.section, [channel.rawValue: rule.wire])
    }

    /// Making an account public accepts everybody who asked to follow it.
    func setPrivate(_ isPrivate: Bool) async throws { try await setPrivacyStatus(isPrivate ? "private" : "public") }
    func setPrivacyStatus(_ status: String) async throws { try await setPreference("privacy_status", status) }
    func setTheme(_ theme: String) async throws { try await setPreference("theme", theme) }
    /// "en" or "ar". The server writes mails and push messages in it.
    func setLanguage(_ language: String) async throws { try await setPreference("language", language) }

    // MARK: Schedules, in UTC

    func schedules() async throws -> [DailySchedule] { try await client.array(.get("settings/schedules")).items }

    func addSchedule(kind: DailySchedule.Kind, start: ClockTime, end: ClockTime) async throws -> String {
        try await addSchedule(kind: kind, start: start.wire, end: end.wire)
    }

    func addSchedule(kind: DailySchedule.Kind, start: String, end: String) async throws -> String {
        let answer: IdResponse = try await client.request(.post("settings/schedules",
            body: ["type": kind.rawValue, "starts_at": start, "ends_at": end]))
        return answer.id
    }

    func removeSchedule(id: String) async throws { try await client.send(.delete("settings/schedules/\(id)")) }

    // MARK: Safety

    func blocked() async throws -> [BlockedRow] { try await client.array(.get("settings/blocked")).items }
    /// `id` is the id of the row, not of the person.
    func unblock(id: String) async throws { try await client.send(.delete("settings/blocked/\(id)")) }

    /// Messages with one of these words never arrive. 200 words at most, of 2 to 60 characters.
    func blockedWords() async throws -> [String] {
        let answer: BlockedWordsResponse = try await client.request(.get("settings/safety/blocked-words"))
        return answer.blockedWords
    }

    /// Answers with the list as the server cleaned it.
    func setBlockedWords(_ words: [String]) async throws -> [String] {
        let answer: BlockedWordsResponse = try await client.request(.post("settings/safety/blocked-words", body: ["words": words]))
        return answer.blockedWords
    }

    // MARK: Requests

    private func post(_ path: String, _ body: any Encodable & Sendable) async throws { try await client.send(.post(path, body: body)) }

    private func setPreference<Value: Encodable & Sendable>(_ section: String, _ value: Value) async throws {
        try await post("settings/preferences", PreferenceBody(section: section, value: value))
    }
}

private struct PreferenceBody<Value: Encodable & Sendable>: Encodable, Sendable {
    let section: String
    let value: Value
}
