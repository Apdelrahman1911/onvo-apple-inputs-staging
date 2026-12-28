import SwiftUI

/// Who sees what, and who gets through.
struct PrivacyView: View {
    private enum Page: Hashable { case countries(CountryRule.Channel), words, blocked }

    @State private var page: Page?
    @State private var asksToGoPublic = false
    @State private var isSavingPrivacy = false
    @State private var words: BlockedWords?
    @State private var blocked: BlockedAccounts?
    @Environment(SettingsStore.self) private var store
    @Environment(Relationships.self) private var people
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    private var settings = SettingsActions()

    var body: some View {
        SettingsPage(tr("settings.home.safety")) {
            LoadedSettings { _, preferences in
                profile(preferences)
                filters
                countries(preferences)
                lists
            }
        }
        .refreshes {
            await store.load()
            await loadLists()
        }
        .task { await loadLists() }
        .navigationDestination(item: $page) { page in
            switch page {
            case .countries(let channel): CountryRuleView(channel: channel) { open(.account) }
            case .words: if let words { BlockedWordsView(words: words) }
            case .blocked: if let blocked { BlockedAccountsView(list: blocked) }
            }
        }
        .alert(tr("settings.privacy.publicTitle"), isPresented: $asksToGoPublic) {
            Button(tr("settings.privacy.publicAction")) { setPrivate(false) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("settings.privacy.publicText")) }
    }

    private func loadLists() async {
        let words = words ?? BlockedWords(api: app.api), blocked = blocked ?? BlockedAccounts(api: app.api)
        (self.words, self.blocked) = (words, blocked)
        async let first: Void = words.load()
        async let second: Void = blocked.load()
        _ = await (first, second)
    }

    // MARK: Groups

    private func profile(_ preferences: AccountPreferences) -> some View {
        GroupedSection(tr("settings.privacy.profile")) {
            ToggleRow(tr("privacy.account"), detail: tr("privacy.hint"), icon: .lock, isOn: Binding { preferences.isPrivate } set: { isPrivate in
                // Going public can not be taken back: the waiting requests are gone.
                if isPrivate { setPrivate(true) } else if settings.isOnline() { asksToGoPublic = true }
            })
            .disabled(isSavingPrivacy)
            ToggleRow(tr("settings.safety.hide_stories_view"), detail: tr("settings.privacy.storiesText"), icon: .incognito,
                      isOn: settings.binding(SafetyPreference.hideStoryViews))
            ToggleRow(tr("settings.safety.hide_likes"), detail: tr("settings.privacy.likesText"), icon: .heart,
                      isOn: settings.binding(SafetyPreference.hideLikes))
            ToggleRow(tr("settings.safety.allow_anon_stories"),
                      detail: tr(preferences.isPrivate ? "settings.privacy.anonStoriesPrivate" : "settings.privacy.anonStoriesText"), icon: .globe,
                      isOn: settings.binding(SafetyPreference.storiesForGuests))
                .disabled(preferences.isPrivate)
        }
    }

    private var filters: some View {
        GroupedSection(tr("settings.privacy.filters")) {
            ToggleRow(tr("settings.safety.allow_only_registered"), detail: tr("settings.privacy.registeredText"), icon: .personCheck,
                      isOn: settings.binding(SafetyPreference.registeredOnly))
            ToggleRow(tr("settings.safety.allow_only_verified"), detail: tr("settings.privacy.verifiedText"), icon: .verified,
                      isOn: settings.binding(SafetyPreference.verifiedOnly))
            ToggleRow(tr("settings.safety.profanity_filter"), detail: tr("settings.privacy.filterText"), icon: .eyeOff,
                      isOn: settings.binding(SafetyPreference.profanityFilter))
        }
    }

    private func countries(_ preferences: AccountPreferences) -> some View {
        GroupedSection(tr("settings.privacy.byCountry"), footer: tr("settings.privacy.byCountryText")) {
            countryRow("settings.privacy.direct", .chat, .direct, preferences)
            countryRow("settings.privacy.questions", .question, .questions, preferences)
        }
    }

    private func countryRow(_ key: String, _ icon: OnvoIcon, _ channel: CountryRule.Channel, _ preferences: AccountPreferences) -> some View {
        let rule = preferences[channel]
        let count = rule.usesList ? tr("settings.privacy.countries", count: rule.countries.count) : nil
        return ActionRow(tr(key), detail: [tr("settings.country.\(rule.mode.rawValue)"), count].compactMap { $0 }.joined(separator: " · "),
                         icon: icon, accessory: .chevron) { page = .countries(channel) }
    }

    private var lists: some View {
        GroupedSection {
            ActionRow(tr("settings.safety.blockedWords"), icon: .text, value: words?.state.value.map { "\($0.count)" }, accessory: .chevron) { page = .words }
            ActionRow(tr("settings.safety.blocked"), icon: .ban, value: blocked?.state.value.map { "\($0.count)" }, accessory: .chevron) { page = .blocked }
        }
    }

    // MARK: Actions

    /// The page on top is not part of the tab's path, so it has to go first.
    private func open(_ section: AppLink.SettingsSection) {
        page = nil
        Task {
            try? await Task.sleep(for: .milliseconds(550))
            router.open(Route.settings(section))
        }
    }

    private func setPrivate(_ isPrivate: Bool) {
        isSavingPrivacy = true
        Task {
            if await settings.run({ try await store.setPrivate(isPrivate) }) {
                if !isPrivate { app.updateRequestCount(0) }
                people.ownProfileChanged()
                app.relationshipsChanged()
                await app.refreshStatus()
            }
            isSavingPrivacy = false
        }
    }
}

#if DEBUG
#Preview("Privacy and safety") { NavigationStack { PrivacyView() }.previewsApp() }
#endif
