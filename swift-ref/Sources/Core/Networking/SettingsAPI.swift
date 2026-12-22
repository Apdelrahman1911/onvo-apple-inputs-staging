import Foundation

/// Account + preferences + safety (web `settings.ts`). Preference sections are
/// sent as `{ section, value }`; the value's snake_case keys are emitted verbatim.
struct SettingsAPI: Sendable {
    let client: APIClient

    func schedules() async throws -> [DailySchedule] {
        try await client.request(.get("settings/schedules"))
    }

    func addSchedule(kind: DailySchedule.Kind, start: String, end: String) async throws -> String {
        let row: IdResponse = try await client.request(.post("settings/schedules",
            body: ["type": kind.rawValue, "starts_at": start, "ends_at": end]))
        return row.id
    }

    func removeSchedule(id: String) async throws {
        _ = try await client.send(.delete("settings/schedules/\(id)"))
    }

    func get() async throws -> SettingsInfo {
        try await client.request(.get("settings"))
    }

    func checkUsername(_ username: String) async throws -> Bool {
        let r: AvailableResponse = try await client.request(.get("settings/username/check", query: ["username": username]))
        return r.available
    }
    func setUsername(_ username: String) async throws { _ = try await client.send(.post("settings/username", body: ["username": username])) }
    func setEmail(_ email: String) async throws { _ = try await client.send(.post("settings/email", body: ["email": email])) }
    func setPhone(_ phone: String) async throws { _ = try await client.send(.post("settings/phone", body: ["phone": phone])) }
    func setGender(_ gender: String) async throws { _ = try await client.send(.post("settings/gender", body: ["gender": gender])) }

    /// Update the profile. Prefer `avatarUploadId` (the file_id we get back
    /// from a CDN upload) over `avatarUrl` — the API resolves the id against
    /// Oblien for namespace + kind validation, so a client can't plant an
    /// arbitrary URL as their avatar. Legacy `avatarUrl` remains supported
    /// (URL-host validated) for older builds.
    func updateProfile(displayName: String? = nil, givenName: String? = nil, bio: String? = nil,
                       avatarUrl: String? = nil, avatarUploadId: String? = nil,
                       country: String? = nil, preferredCategories: [String]? = nil) async throws {
        _ = try await client.send(.post("settings/profile", body: ProfileBody(
            display_name: displayName, given_name: givenName, bio: bio,
            avatar_url: avatarUrl, avatar_upload_id: avatarUploadId,
            country: country, preferred_categories: preferredCategories)))
    }

    func setLinks(_ links: [LinkInput]) async throws {
        _ = try await client.send(.post("settings/links", body: LinksBody(links: links)))
    }

    func setPassword(current: String, new: String) async throws {
        _ = try await client.send(.post("settings/password", body: PasswordBody(current_password: current, new_password: new)))
    }

    // Preferences — one typed method per section.
    func setSafety(_ key: Preferences.Safety.CodingKeys, enabled: Bool) async throws {
        try await setPreference(section: "safety", value: [key.rawValue: enabled])
    }
    func setInbox(_ value: Preferences.Inbox) async throws { try await setPreference(section: "inbox", value: value) }
    func setNotifications(_ value: Preferences.Notifications) async throws { try await setPreference(section: "notifications", value: value) }
    func setTheme(_ theme: String) async throws { try await setPreference(section: "theme", value: theme) }
    func setLanguage(_ language: String) async throws { try await setPreference(section: "language", value: language) }
    func setPrivacyStatus(_ status: String) async throws { try await setPreference(section: "privacy_status", value: status) }

    private func setPreference<V: Encodable>(section: String, value: V) async throws {
        _ = try await client.send(.post("settings/preferences", body: PrefBody(section: section, value: value)))
    }

    /// onvo Plus custom link card (OG); empty/null clears.
    @discardableResult
    func setOg(accent: String?, tagline: String?) async throws -> OgPrefs? {
        let r: OgResponse = try await client.request(.put("settings/og", body: OgBody(accent: accent, tagline: tagline)))
        return r.og
    }

    func blocked() async throws -> [BlockedRow] { try await client.request(.get("settings/blocked")) }
    func unblock(id: String) async throws { _ = try await client.send(.delete("settings/blocked/\(id)")) }

    func deleteAccount(action: AccountAction) async throws {
        _ = try await client.send(.post("settings/account/delete", body: ["action": action.rawValue]))
    }
    enum AccountAction: String, Sendable { case delete, deactivate }

    func blockedWords() async throws -> [String] {
        let r: BlockedWordsResponse = try await client.request(.get("settings/safety/blocked-words"))
        return r.blockedWords
    }
    func setBlockedWords(_ words: [String]) async throws -> [String] {
        let r: BlockedWordsResponse = try await client.request(.post("settings/safety/blocked-words", body: WordsBody(words: words)))
        return r.blockedWords
    }

    struct LinkInput: Encodable, Sendable { let type: String; let url: String; let title: String? }

    private struct ProfileBody: Encodable {
        let display_name: String?; let given_name: String?; let bio: String?
        let avatar_url: String?; let avatar_upload_id: String?
        let country: String?; let preferred_categories: [String]?
    }
    private struct LinksBody: Encodable { let links: [LinkInput] }
    private struct PasswordBody: Encodable { let current_password: String; let new_password: String }
    private struct PrefBody<V: Encodable>: Encodable { let section: String; let value: V }
    private struct OgBody: Encodable { let accent: String?; let tagline: String? }
    private struct WordsBody: Encodable { let words: [String] }
}
