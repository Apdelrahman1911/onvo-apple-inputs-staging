import SwiftUI

/// From which countries messages may come.
struct CountryRuleView: View {
    let channel: CountryRule.Channel
    /// To the page where the own country is chosen.
    let openAccount: () -> Void

    /// What is on the screen. A list that is still empty is not a rule yet.
    @State private var draft: CountryRule?
    @State private var hasUnsent = false
    @State private var isAdding = false
    @State private var pause = Debouncer(delay: .milliseconds(800))
    @Environment(SettingsStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    private var settings = SettingsActions()

    init(channel: CountryRule.Channel, openAccount: @escaping () -> Void) {
        self.channel = channel
        self.openAccount = openAccount
    }

    private var rule: CountryRule { draft ?? store.preferences?[channel] ?? CountryRule(mode: .all) }

    var body: some View {
        SettingsPage(tr(channel == .direct ? "settings.privacy.direct" : "settings.privacy.questions")) {
            LoadedSettings { info, _ in
                GroupedSection(footer: tr(rule.mode == .all ? "settings.country.allText" : "settings.country.unknown")) {
                    ForEach(CountryRule.Mode.allCases, id: \.self) { mode in
                        ActionRow(tr("settings.country.\(mode.rawValue)"), accessory: rule.mode == mode ? .check : .none) { choose(mode) }
                    }
                }
                if rule.mode == .same, info.user.country == nil {
                    InfoNote(tr("settings.country.noneSet"), icon: .globe, tone: .warning, actionTitle: tr("settings.home.signIn"), action: openAccount)
                }
                if rule.usesList { list }
            }
            .onvoAnimation(value: rule.mode)
        }
        .sheet(isPresented: $isAdding) {
            CountryAdder(chosen: Set(rule.countries), isFull: rule.countries.count >= CountryRule.maxCountries) { add($0) } remove: { remove($0) }
        }
        .onChange(of: scenePhase) { if scenePhase != .active { flush() } }
        .onDisappear(perform: flush)
    }

    private var list: some View {
        GroupedSection(tr("settings.country.selected")) {
            if rule.countries.isEmpty {
                Hint(tr("settings.country.pickOne"), icon: .info)
                    .padding(.horizontal, OnvoSpacing.lg)
                    .padding(.vertical, OnvoSpacing.sm)
            }
            ForEach(rule.countries, id: \.self) { code in
                HStack(spacing: 0) {
                    if let country = OnvoCountry.byCode[code] {
                        CountryRow(country: country)
                    } else {
                        OnvoRow(OnvoFormat.leftToRight(code))
                    }
                    IconButton(.close, label: tr("settings.country.remove", ["country": CountryNames.name(code)])) { remove(code) }
                        .padding(.trailing, OnvoSpacing.sm)
                }
                .transition(.opacity)
            }
            ActionRow(tr("settings.country.add"), icon: .plus) { isAdding = true }
                .disabled(rule.countries.count >= CountryRule.maxCountries)
        }
        .onvoAnimation(value: rule.countries)
    }

    // MARK: Changing

    private func choose(_ mode: CountryRule.Mode) {
        guard mode != rule.mode, settings.isOnline() else { return }
        Haptics.play(.select)
        // The countries stay on the screen when somebody only switches between the two lists.
        draft = CountryRule(mode: mode, countries: rule.countries)
        hasUnsent = true
        if rule.usesList {
            if rule.countries.isEmpty { isAdding = true } else { schedule() }
        } else {
            flush()
        }
    }

    private func add(_ code: String) { change { $0.countries.insert(code, at: 0) } }
    private func remove(_ code: String) { change { $0.countries.removeAll { $0 == code } } }

    private func change(_ edit: (inout CountryRule) -> Void) {
        guard settings.isOnline() else { return }
        var next = rule
        edit(&next)
        draft = next
        hasUnsent = true
        schedule()
    }

    /// Several countries in a row are one request.
    private func schedule() { pause { flush() } }

    private func flush() {
        pause.cancel()
        guard hasUnsent, let rule = draft, rule.isValid else { return }
        hasUnsent = false
        // The connection went away in the last moment. What is not saved does not stay on the screen.
        guard settings.isOnline() else { return draft = nil }
        let channel = channel
        settings.save {
            do {
                try await store.set(rule, for: channel)
            } catch {
                // Back to what the server has, unless something newer was chosen.
                if draft == rule { draft = nil }
                throw error
            }
        }
    }
}

/// Every country with a check mark. Several can be chosen in one go.
private struct CountryAdder: View {
    /// What the page shows. It does not take a country without a connection.
    let chosen: Set<String>
    let isFull: Bool
    @State private var query = ""
    let add: (String) -> Void
    let remove: (String) -> Void

    init(chosen: Set<String>, isFull: Bool, add: @escaping (String) -> Void, remove: @escaping (String) -> Void) {
        self.chosen = chosen
        self.isFull = isFull
        self.add = add
        self.remove = remove
    }

    var body: some View {
        let countries = CountryNames.matching(query)
        VStack(spacing: 0) {
            SheetHeader(tr("settings.country.add"), subtitle: chosen.isEmpty ? nil : tr("settings.privacy.countries", count: chosen.count))
            SearchField(text: $query, prompt: tr("settings.country.search"))
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.sm)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(countries) { country in
                        Button { toggle(country.id) } label: { CountryRow(country: country, isSelected: chosen.contains(country.id)) }
                            .buttonStyle(.row)
                            .disabled(isFull && !chosen.contains(country.id))
                    }
                    if countries.isEmpty { EmptyState(icon: .search, title: tr("settings.country.noResults")) }
                }
                .readableWidth()
                .padding(.bottom, OnvoSpacing.xl)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .sensoryFeedback(.selection, trigger: chosen)
    }

    private func toggle(_ code: String) {
        if chosen.contains(code) { remove(code) } else { add(code) }
    }
}

#if DEBUG
#Preview("Countries") { NavigationStack { CountryRuleView(channel: .direct) {} }.previewsApp() }
#endif
