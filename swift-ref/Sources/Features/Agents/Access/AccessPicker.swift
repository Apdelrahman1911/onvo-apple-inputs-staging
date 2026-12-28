import SwiftUI

/// What the next agent may do, and for how long.
struct AccessPicker: View {
    @Binding var choice: AgentChoice
    let games: AgentGames
    @State private var isEditing = false
    @Environment(SettingsStore.self) private var store
    @Environment(\.isOnSheet) private var isOnSheet

    private var board: AgentBoard { store.agents }
    /// Everything but full access needs the list of permissions.
    private var needsCatalog: Bool { choice.kind != .full && board.catalog.value == nil }

    var body: some View {
        GroupedSection(tr("agents.access.title"), isRaised: isOnSheet) {
            ForEach(AgentChoice.Kind.allCases, id: \.self, content: option)
            if choice.kind == .game { ProjectRow(title: tr("agents.access.gameField"), game: $choice.game, games: games) }
            if needsCatalog {
                if board.catalog.error != nil {
                    ActionRow(tr("agents.limits.retry"), icon: .refresh) { Task { await board.loadCatalog() } }
                } else {
                    OnvoRow(tr("agents.limits.loading"), accessory: .loading)
                }
            }
            // The editor asks for the time itself.
            if choice.kind == .custom {
                ActionRow(tr("agents.access.customize"), icon: .sliders,
                          value: choice.limits.map { tr("agents.limits.count", count: $0.scopes.count) }, accessory: .chevron) { isEditing = true }
            } else {
                LifeRow(title: tr("agents.access.duration"), life: $choice.life)
            }
        }
        .onvoAnimation(value: choice.kind)
        .task { await board.loadCatalog() }
        .task { if games.projects.value == nil { await games.load() } }
        .onChange(of: games.projects.value?.count) { chooseOnly() }
        .sheet(isPresented: $isEditing) {
            AccessEditor(choice.limits, games: games) { limits in
                choice.limits = limits
                choice.kind = .custom
            }
        }
    }

    private func option(_ kind: AgentChoice.Kind) -> some View {
        let isOn = choice.kind == kind
        return Button { choose(kind) } label: {
            HStack(alignment: .top, spacing: OnvoSpacing.md) {
                Icon(isOn ? .checkCircle : Self.icons[kind] ?? .key, filled: isOn, size: 22)
                    .foregroundStyle(isOn ? OnvoColor.accent : OnvoColor.textSecondary)
                    .frame(minWidth: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("agents.access.\(kind.rawValue)")).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    if kind != .custom {
                        Text(tr("agents.access.\(kind.rawValue)Text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.vertical, 11)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private static let icons: [AgentChoice.Kind: OnvoIcon] = [.full: .key, .game: .games, .read: .eye, .custom: .sliders]

    private func choose(_ kind: AgentChoice.Kind) {
        Haptics.play(.select)
        // Custom access counts once something was put together.
        if kind == .custom, choice.limits == nil { return isEditing = true }
        choice.kind = kind
        chooseOnly()
    }

    /// With a single project there is nothing to choose.
    private func chooseOnly() {
        guard choice.kind == .game, choice.game == nil, let projects = games.projects.value, projects.count == 1 else { return }
        choice.game = projects[0].id
    }
}
