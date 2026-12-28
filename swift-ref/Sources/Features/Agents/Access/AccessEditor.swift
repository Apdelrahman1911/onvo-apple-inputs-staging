import SwiftUI

/// Access put together permission by permission.
struct AccessEditor: View {
    private let given: AgentLimits?
    private let games: AgentGames
    private let apply: (AgentLimits) -> Void
    @State private var limits: AgentLimits?
    @State private var query = ""
    @Environment(SettingsStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    init(_ limits: AgentLimits?, games: AgentGames, apply: @escaping (AgentLimits) -> Void) {
        given = limits
        self.games = games
        self.apply = apply
        _limits = State(initialValue: limits)
    }

    private var catalog: AgentPermissions? { store.agents.catalog.value }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("agents.access.title"))
            if let catalog, let limits {
                editor(limits, catalog)
            } else if store.agents.catalog.error != nil {
                EmptyState(art: .broken, title: tr("agents.error.network")) {
                    OnvoButton(tr("agents.limits.retry"), icon: .refresh, kind: .secondary) { await start() }
                }
                .frame(maxHeight: .infinity)
            } else {
                ScrollView { SettingsSkeleton(groups: [2, 5], label: "agents.limits.loading").padding(OnvoSpacing.page) }
            }
        }
        .environment(\.isOnSheet, true)
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .task { await start() }
    }

    private func start() async {
        await store.agents.loadCatalog()
        if limits == nil, let catalog { limits = AgentLimits(.account, catalog) }
        if games.projects.value == nil { await games.load() }
    }

    // MARK: Page

    private func editor(_ limits: AgentLimits, _ catalog: AgentPermissions) -> some View {
        let change = Binding { self.limits ?? limits } set: { self.limits = $0 }
        let problem = limits.problem(catalog, mine: games.ids)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                AccessTarget(limits: change, catalog: catalog, games: games)
                presets(change, catalog)
                SearchField(text: $query, prompt: tr("agents.limits.search")).accessibilityLabel(tr("agents.limits.filter"))
                permissions(change, catalog)
                GroupedSection(isRaised: true) { LifeRow(title: tr("agents.limits.duration"), life: change.life) }
                if limits.needsRegistration { InfoNote(tr("agents.limits.needsGame"), icon: .info) }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.bottom, OnvoSpacing.xl)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .bottomActionBar {
            VStack(spacing: OnvoSpacing.sm) {
                if limits.isSensitive(catalog) {
                    ToggleRow(tr("agents.limits.sensitive"), icon: .warning, isOn: change.isConfirmed)
                } else if problem == .noScope {
                    Hint(tr("agents.limits.selectOne"), icon: .info)
                }
                OnvoButton(tr("agents.limits.apply"), size: .large, fullWidth: true) {
                    apply(limits)
                    dismiss()
                }
                .disabled(problem != nil)
            }
        }
    }

    private func presets(_ limits: Binding<AgentLimits>, _ catalog: AgentPermissions) -> some View {
        let current = limits.wrappedValue.preset(catalog)
        return VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Text(tr("agents.limits.presets") + (current == nil ? " · " + tr("agents.access.custom") : ""))
                .onvoFont(.headline)
                .foregroundStyle(OnvoColor.text)
                .accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: OnvoSpacing.sm) {
                ForEach(limits.wrappedValue.presets, id: \.self) { preset in
                    Chip(Self.name(preset), isOn: current == preset) {
                        Haptics.play(.select)
                        limits.wrappedValue.apply(preset, catalog)
                    }
                }
            }
        }
    }

    private static func name(_ preset: AgentLimits.Preset) -> String {
        switch preset {
        case .people: tr("agents.limits.presetPeople")
        case .community: tr("agents.limits.presetCommunity")
        case .build: tr("agents.limits.presetBuild")
        case .review: tr("agents.access.read")
        case .release: tr("agents.limits.presetReleases")
        }
    }

    @ViewBuilder
    private func permissions(_ limits: Binding<AgentLimits>, _ catalog: AgentPermissions) -> some View {
        let groups = limits.wrappedValue.groups(catalog, matching: query, language: L.shared.locale.rawValue)
        if groups.isEmpty { EmptyState(icon: .search, title: tr("agents.limits.noMatch")).frame(maxWidth: .infinity) }
        ForEach(groups, id: \.category) { group in
            GroupedSection(AgentText.group(group.category), isRaised: true) {
                ForEach(group.permissions) { permission in
                    PermissionRow(permission: permission, isOn: limits.wrappedValue.scopes.contains(permission.id)) {
                        Haptics.play(.select)
                        limits.wrappedValue.toggle(permission.id)
                    }
                }
            }
        }
    }
}

/// One permission: a check mark, and on request the single actions behind it.
struct PermissionRow: View {
    let permission: AgentPermission
    var isOn = true
    /// Nil only shows it.
    var toggle: (() -> Void)?
    @State private var isOpen = false

    private var language: String { L.shared.locale.rawValue }
    private var isDestructive: Bool { permission.actions.contains(where: \.destructive) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                if let toggle {
                    Button(action: toggle) { title }
                        .buttonStyle(.row)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
                } else {
                    title.accessibilityElement(children: .combine)
                }
                if !permission.actions.isEmpty {
                    IconButton(isOpen ? .chevronUp : .chevronDown,
                               label: tr("agents.limits.actions") + ", " + permission.title.text(in: language)) {
                        withOnvoAnimation { isOpen.toggle() }
                    }
                    .padding(.top, 6)
                    .padding(.trailing, OnvoSpacing.sm)
                }
            }
            if isOpen { actions }
        }
    }

    private var title: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            if toggle != nil {
                Icon(.checkCircle, filled: isOn, size: 22)
                    .foregroundStyle(isOn ? OnvoColor.accent : OnvoColor.textTertiary)
                    .frame(minWidth: 26)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: permission.title.text(in: language)).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                Text(verbatim: permission.description.text(in: language)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                if isDestructive { danger }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, OnvoSpacing.lg)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    private var danger: some View {
        HStack(spacing: 4) {
            Icon(.warning, size: 14)
            Text(tr("agents.limits.destructive")).onvoFont(.caption)
        }
        .foregroundStyle(OnvoColor.danger)
        .padding(.top, 2)
    }

    /// The names and texts of the server, which are written for developers and in English.
    private var actions: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            ForEach(permission.actions) { action in
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: action.name).onvoFont(.meta, weight: .semibold)
                        .foregroundStyle(action.destructive ? OnvoColor.danger : OnvoColor.text)
                    Text(verbatim: action.description).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .leftToRight)
        .padding(.leading, toggle == nil ? OnvoSpacing.lg : 54)
        .padding(.trailing, OnvoSpacing.lg)
        .padding(.bottom, OnvoSpacing.md)
        .transition(.opacity)
    }
}
