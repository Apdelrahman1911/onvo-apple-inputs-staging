import Foundation
import Observation

/// The settings of this login, shared by every screen that shows or changes one.
///
/// A change shows at once and is sent in turn: requests never overtake each other, and one that
/// waits goes out with the newest value. A failed change falls back to what the server has.
/// Nothing can be saved before the settings are loaded, because the server replaces whole groups.
@MainActor @Observable
final class SettingsStore {
    /// What the server has.
    private(set) var info: LoadState<SettingsInfo> = .idle
    /// The copy of the last visit, for the moment until the first answer.
    private var remembered: SettingsInfo?
    private(set) var edits = SettingsEdits()
    private(set) var agents: AgentBoard

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastTurn: Task<Void, Never>?
    @ObservationIgnored private var waitingRead: Task<Void, Never>?
    @ObservationIgnored private var loadedAt: Date?
    /// When the server itself last said what is saved. A copy from the disk does not count.
    @ObservationIgnored private var confirmedAt: Date?

    init(api: OnvoAPI, defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.api = api
        self.defaults = defaults
        self.now = now
        agents = AgentBoard(api: api)
    }

    /// The login is over. Nothing of it may stay in memory.
    func end() {
        info = .idle
        remembered = nil
        edits = SettingsEdits()
        agents.end()
    }

    /// A password change starts a new login even when the account stays on screen.
    func renewAgents() {
        agents.end()
        agents = AgentBoard(api: api)
    }

    var shown: SettingsInfo? { info.value ?? remembered }
    /// With the changes that are still on their way.
    var preferences: AccountPreferences? { shown.map { edits.over(AccountPreferences($0.preferences)) } }

    // MARK: Loading

    func load() async {
        // A read that has not started yet will be as new as this one.
        if let waitingRead { return await waitingRead.value }
        let task = Task<Void, Never> {
            _ = try? await turn {
                self.waitingRead = nil
                await self.read()
                await self.sendLanguage()
            }
        }
        waitingRead = task
        await task.value
    }

    /// For screens of this area: going back and forth does not ask again.
    func loadIfStale() async {
        if info.value != nil, let loadedAt, now().timeIntervalSince(loadedAt) < 60 { return }
        await load()
    }

    private static let request = Endpoint.get("settings", cache: true)

    /// Keep the private answer local to the editor. Never replace the shared settings snapshot.
    func loadPersonalDetails() async -> SettingsInfo.User? {
        var user: SettingsInfo.User?
        try? await turn { user = try await self.api.settings.personalDetails() }
        return user
    }

    private func read() async {
        info.begin()
        if shown == nil { remembered = await api.client.cached(Self.request) }
        do {
            info.finish(.success(try await api.client.request(Self.request)))
            loadedAt = now()
        } catch {
            info.finish(.failure(error))
        }
    }

    /// Straight from the server, for saving a whole section on top of it.
    private func confirm() async throws {
        if let confirmedAt, now().timeIntervalSince(confirmedAt) < 60 { return }
        info.finish(.success(try await api.settings.get()))
        loadedAt = now()
        confirmedAt = now()
    }

    /// The saved settings. Throws while they can not be loaded.
    private func saved() async throws -> AccountPreferences {
        if info.value == nil { await read() }
        guard let value = info.value else { throw info.error ?? .transport(URLError(.notConnectedToInternet)) }
        return AccountPreferences(value.preferences)
    }

    // MARK: Switches

    func set(_ key: SafetyPreference, to value: Bool) async throws {
        try await save(\.safety, key, value, saved: { $0.safety[key] }) { try await self.api.settings.set(key, to: $0) }
            taken: { $0.setSafety(key, $1) }
    }

    func set(_ key: InboxPreference, to value: Bool) async throws {
        try await save(\.inbox, key, value, saved: { $0.inbox[key] }) { try await self.api.settings.set(key, to: $0) }
            taken: { $0.setInbox(key, $1) }
    }

    func setDirectAudience(_ audience: DirectAudience) async throws {
        try await save(\.audiences, DirectAudience.field, audience, saved: { $0.directAudience }) {
            try await self.api.settings.setDirectAudience($0)
        } taken: { $0.setDirectAudience($1) }
    }

    /// Lists that are still empty stay on the screen and are not sent.
    func set(_ rule: CountryRule, for channel: CountryRule.Channel) async throws {
        guard rule.isValid else { return }
        try await save(\.countries, channel, rule.wire, saved: { $0[channel].wire }) { try await self.api.settings.set($0, for: channel) }
            taken: { $0.setCountries($1, channel) }
    }

    /// The server replaces this section as a whole, so all waiting changes go together.
    func set(_ key: NotificationPreference, to value: Bool) async throws {
        edits.notifications[key] = value
        try await turn {
            let wanted = self.edits
            guard !wanted.notifications.isEmpty else { return }
            do {
                try await self.confirm()
                let old = try await self.saved().notifications
                let next = wanted.over(old)
                if wanted.notifications.contains(where: { old[$0.key] != $0.value }) {
                    try await self.api.settings.set(next)
                    self.commit { $0.setNotifications(next) }
                    self.confirmedAt = self.now()
                }
                self.forget(wanted.notifications)
            } catch {
                self.forget(wanted.notifications)
                throw error
            }
        }
    }

    /// Changes made in the meantime stay: their own turn comes next.
    private func forget(_ sent: [NotificationPreference: Bool]) {
        for (key, value) in sent where edits.notifications[key] == value { edits.notifications[key] = nil }
    }

    private func save<Key: Hashable, Value: Equatable>(
        _ list: WritableKeyPath<SettingsEdits, [Key: Value]>, _ key: Key, _ value: Value,
        saved: @escaping (AccountPreferences) -> Value, send: @escaping (Value) async throws -> Void,
        taken: @escaping (inout SettingsInfo.RawPreferences, Value) -> Void
    ) async throws {
        edits[keyPath: list][key] = value
        try await turn {
            // An earlier turn already took the newest value along.
            guard let wanted = self.edits[keyPath: list][key] else { return }
            do {
                if saved(try await self.saved()) != wanted {
                    try await send(wanted)
                    self.commit { taken(&$0, wanted) }
                }
                if self.edits[keyPath: list][key] == wanted { self.edits[keyPath: list][key] = nil }
            } catch {
                // A newer change of the same switch speaks for itself.
                guard self.edits[keyPath: list][key] == wanted else { return }
                self.edits[keyPath: list][key] = nil
                throw error
            }
        }
    }

    // MARK: Waits for the server

    /// Making an account public accepts nobody by surprise, so it shows only what is saved.
    func setPrivate(_ isPrivate: Bool) async throws {
        try await turn {
            guard try await self.saved().isPrivate != isPrivate else { return }
            try await self.api.settings.setPrivate(isPrivate)
            self.commit { $0.setPrivate(isPrivate) }
        }
    }

    func setUsername(_ name: String) async throws {
        try await change { try await self.api.settings.setUsername(name) } then: { $0.username = name }
    }

    func setEmail(_ email: String) async throws {
        try await change { try await self.api.settings.setEmail(email) } then: {
            $0.email = email
            $0.emailVerified = false
        }
    }

    func setPhone(_ phone: String) async throws {
        try await change { try await self.api.settings.setPhone(phone) } then: { $0.phone = phone }
    }

    /// An empty text takes it back.
    func setGender(_ gender: String) async throws {
        try await change { try await self.api.settings.setGender(gender) } then: { $0.gender = gender.isEmpty ? nil : gender }
    }

    /// One profile write, including the two visibility choices.
    func setPersonalDetails(_ details: PersonalDetails) async throws {
        guard let changes = details.update else { throw PersonalDetails.Invalid.incomplete }
        try await change { try await self.api.settings.update(changes) } then: {
            $0.gender = changes.gender
            $0.country = changes.country
            $0.showCountry = details.showCountry
            $0.showGender = details.showGender
            $0.profileSetupRequired = false
        }
    }

    func setCountry(_ code: String) async throws {
        try await change { try await self.api.settings.update(ProfileUpdate(country: code)) } then: { $0.country = code }
    }

    /// Whether the profile shows the public room this person plays in.
    func setShowsRoom(_ shows: Bool) async throws {
        try await change { try await self.api.settings.update(ProfileUpdate(showRoom: shows)) } then: { $0.showRoom = shows }
    }

    private func change(_ send: @escaping () async throws -> Void, then update: @escaping (inout SettingsInfo.User) -> Void) async throws {
        try await turn {
            try await send()
            if var copy = self.remembered {
                update(&copy.user)
                self.remembered = copy
            }
            guard var info = self.info.value else { return }
            update(&info.user)
            self.info = .loaded(info)
        }
    }

    // MARK: Language

    private static let unsentLanguage = "onvo.settings.unsentLanguage"

    /// Mails and pushes are written in it. A failure is not worth a message: it goes again with the next load.
    func syncLanguage(_ language: String) async {
        defaults.set(language, forKey: Self.unsentLanguage)
        try? await turn { await self.sendLanguage() }
    }

    private func sendLanguage() async {
        guard let language = defaults.string(forKey: Self.unsentLanguage),
              (try? await api.settings.setLanguage(language)) != nil else { return }
        if defaults.string(forKey: Self.unsentLanguage) == language { defaults.removeObject(forKey: Self.unsentLanguage) }
    }

    // MARK: One at a time

    private func commit(_ change: (inout SettingsInfo.RawPreferences) -> Void) {
        guard var info = info.value else { return }
        info.save(change)
        self.info = .loaded(info)
    }

    /// Runs after everything that was asked for before it, also when the screen has gone.
    private func turn(_ work: @escaping @MainActor () async throws -> Void) async throws {
        let before = lastTurn
        let task = Task {
            await before?.value
            try await work()
        }
        lastTurn = Task { _ = try? await task.value }
        try await task.value
    }
}
