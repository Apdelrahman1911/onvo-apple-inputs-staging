import SwiftUI

/// Everything about one connection, and its end.
struct AgentDetails: View {
    private let given: AgentAccess
    private let games: AgentGames
    @State private var asks = false
    @State private var isEnding = false
    @State private var problem: AgentProblem?
    @Environment(SettingsStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    private enum End: String { case disconnect, cancel, remove }

    init(agent: AgentAccess, games: AgentGames) {
        given = agent
        self.games = games
    }

    private var board: AgentBoard { store.agents }
    /// A link that waits can turn into an agent while this is open.
    private var agent: AgentAccess { board.list.value?.first { $0.id == given.id } ?? given }
    private var summary: AgentSummary { AgentSummary(agent, catalog: board.catalog.value) }
    private var end: End { agent.isConnected() ? .disconnect : agent.isPending() ? .cancel : .remove }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("agents.detail.title"))
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                    head
                    if let id = agent.gameId, games.project(id) != nil { project(id) }
                    facts
                    permissions
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
                .readableWidth()
            }
            .bottomActionBar {
                VStack(spacing: OnvoSpacing.sm) {
                    if let problem { Hint(tr(problem.textKey), icon: .alert, tone: .danger) }
                    OnvoButton(tr(buttonKey), kind: .destructive, size: .large, fullWidth: true, isLoading: isEnding) { asks = true }
                }
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .alert(tr("agents.end.\(end.rawValue)Title"), isPresented: $asks) {
            Button(tr(buttonKey), role: .destructive, action: finish)
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("agents.end.\(end.rawValue)Text")) }
    }

    private var head: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.lg) {
            AgentMark(mark: summary.mark, size: 60)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: AgentText.title(summary.title)).onvoFont(.title2).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
                Text(tr(agent.accountWide ? "agents.detail.fullText" : agent.gameId != nil ? "agents.detail.gameText" : "agents.detail.customText"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, OnvoSpacing.sm)
    }

    private func project(_ id: String) -> some View {
        let version = agent.latestVersion ?? 0
        return Button {
            router.afterClosing(dismiss) { $0.open(Route.project(ProjectTarget(id: id, version: version > 0 ? version : nil))) }
        } label: {
            HStack(spacing: OnvoSpacing.md) {
                CoverImage(games.cover(id), title: games.title(id), ratio: .wide, radius: OnvoRadius.md).frame(width: 96)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: games.title(id)).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(version > 0 ? tr("agents.detail.build", ["version": version]) : tr("agents.detail.draft"))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.accent)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(OnvoSpacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .cardSurface(isRaised: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var facts: some View {
        GroupedSection(isRaised: true) {
            fact("agents.detail.connection", connection)
            if let date = agent.createdAt { fact("agents.detail.created", AgentText.dateTime(date)) }
            if let date = agent.expiresAt {
                fact("agents.detail.expires", AgentText.dateTime(date))
            } else {
                fact("agents.detail.duration", tr("agents.duration.none"))
            }
            if agent.channel != .pair {
                fact("agents.detail.lastUsed", agent.lastUsedAt.map(AgentText.dateTime) ?? tr("agents.detail.never"))
            }
        }
    }

    private var connection: String {
        switch agent.channel {
        case .oauth: "MCP"
        case .pair: tr("agents.detail.oneTime")
        case .key, nil: tr("agents.detail.key")
        }
    }

    private func fact(_ key: String, _ value: String) -> some View {
        OnvoRow(tr(key), value: value).accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var permissions: some View {
        if !agent.accountWide, let catalog = board.catalog.value {
            let allowed = catalog.permissions.filter { agent.scopes.contains($0.id) }
            let groups = Dictionary(grouping: allowed, by: \.category)
            ForEach(groups.keys.sorted(), id: \.self) { category in
                GroupedSection(AgentText.group(category), isRaised: true) {
                    ForEach(groups[category] ?? []) { PermissionRow(permission: $0) }
                }
            }
        }
    }

    // MARK: The end

    private var buttonKey: String {
        switch end {
        case .disconnect: "agents.detail.disconnect"
        case .cancel: "agents.connect.cancelLink"
        case .remove: "agents.detail.remove"
        }
    }

    private func finish() {
        guard NetworkStatus.shared.isOnline else { return problem = .offline }
        let id = agent.id, end = end
        isEnding = true
        problem = nil
        Task {
            defer { isEnding = false }
            do {
                if end == .cancel { try await board.cancelLink(id) } else { try await board.disconnect(id) }
                switch end {
                case .disconnect: toasts.success(tr("agents.end.disconnected"))
                case .cancel: toasts.success(tr("agents.end.canceled"))
                case .remove: toasts.success(tr("agents.end.removed"))
                }
                dismiss()
            } catch {
                problem = AgentText.problem(error, replacing: true)
            }
        }
    }
}
