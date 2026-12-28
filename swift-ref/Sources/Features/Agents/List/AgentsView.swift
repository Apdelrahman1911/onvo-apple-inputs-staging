import SwiftUI

/// Who works for this account, and how to bring in one more.
struct AgentsView: View {
    @State private var games: AgentGames?
    @State private var shown: AgentAccess?
    @State private var isConnecting = false
    @Environment(SettingsStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.scenePhase) private var scenePhase

    private var board: AgentBoard { store.agents }

    /// A new state of the wait starts the questions anew, and the background ends them.
    private struct Watch: Equatable { let isActive: Bool, isWaiting: Bool, board: ObjectIdentifier }

    var body: some View {
        SettingsPage(tr("agents.title"), offline: tr("agents.offline")) {
            if let games, board.list.value != nil {
                content(games)
            } else if let error = board.list.error {
                failure(error)
            } else {
                SettingsSkeleton(groups: [2, 4], label: "agents.loading")
            }
        }
        .refreshes { await board.load() }
        .task(id: Watch(isActive: scenePhase == .active, isWaiting: board.isWaiting, board: ObjectIdentifier(board))) {
            guard scenePhase == .active else { return }
            await board.load()
            await board.watch()
        }
        .task(id: ObjectIdentifier(board)) {
            let games = games ?? AgentGames(api: app.api)
            self.games = games
            await board.loadCatalog()
            await games.load()
        }
        .task(id: gamesInList) { await games?.name(gamesInList) }
        .onChange(of: ObjectIdentifier(board)) {
            isConnecting = false
            shown = nil
        }
        .onChange(of: board.request?.id) { previous, _ in
            if let previous { AgentClipboard.clear(previous) }
        }
        .onChange(of: board.arrivals) {
            Haptics.play(.success)
            toasts.success(tr("agents.entry.connected"))
        }
        .sheet(isPresented: $isConnecting) { if let games { ConnectSheet(games: games) } }
        .sheet(item: $shown) { agent in if let games { AgentDetails(agent: agent, games: games) } }
    }

    private var gamesInList: [String] {
        games?.projects.isLoading == true ? [] : (board.list.value ?? []).compactMap(\.gameId)
    }

    @ViewBuilder
    private func failure(_ error: any Error) -> some View {
        let problem = AgentProblem(error, isOnline: NetworkStatus.shared.isOnline)
        EmptyState(art: problem == .offline ? .offline : .broken, title: tr(problem.textKey)) {
            OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary) { await board.load() }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: List

    @ViewBuilder
    private func content(_ games: AgentGames) -> some View {
        if board.connected.isEmpty {
            // Nothing to look at yet, so the page is about the first agent.
            Text(tr("agents.connect.title")).onvoFont(.title2).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
            ConnectPanel(games: games)
        } else {
            group("agents.list.connected", board.connected, games)
            OnvoButton(tr("agents.list.another"), icon: .plus, kind: .secondary, size: .large, fullWidth: true) { isConnecting = true }
        }
        if !board.pending.isEmpty { group("agents.list.pending", board.pending, games) }
        if !board.ended.isEmpty { group("agents.list.ended", board.ended, games) }
        if board.connected.contains(where: board.canBuild) { AgentIdeas() }
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            Text(tr("agents.help.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
            Text(tr("agents.help.text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func group(_ title: String, _ agents: [AgentAccess], _ games: AgentGames) -> some View {
        GroupedSection(tr(title)) {
            ForEach(agents) { agent in
                Button { shown = agent } label: {
                    AgentRow(summary: AgentSummary(agent, catalog: board.catalog.value), games: games)
                }
                .buttonStyle(.row)
            }
        }
        .onvoAnimation(value: agents.map(\.id))
    }
}

struct AgentRow: View {
    let summary: AgentSummary
    let games: AgentGames

    private var isOver: Bool { summary.activity == .disconnected }

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            AgentMark(mark: summary.mark).opacity(isOver ? 0.55 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: AgentText.title(summary.title)).onvoFont(.callout, weight: .semibold)
                    .foregroundStyle(isOver ? OnvoColor.textSecondary : OnvoColor.text)
                HStack(spacing: 6) {
                    if case .game(let id) = summary.access {
                        CoverImage(games.cover(id), title: "", ratio: .square, radius: 5).frame(width: 20).accessibilityHidden(true)
                    }
                    Text(verbatim: AgentText.access(summary.access, games: games)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                Text(verbatim: AgentText.activity(summary.activity)).onvoFont(.meta).foregroundStyle(OnvoColor.textTertiary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Something to ask a connected agent for.
private struct AgentIdeas: View {
    @State private var copied: String?

    var body: some View {
        GroupedSection(tr("agents.start.heading"), footer: tr("agents.start.text")) {
            ForEach(["wave", "rally", "skate", "hide"], id: \.self) { idea in
                Button { copy(idea) } label: {
                    HStack(alignment: .top, spacing: OnvoSpacing.md) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("agents.idea.\(idea).title")).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                            Text(tr("agents.idea.\(idea).text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Icon(copied == idea ? .check : .copy, size: 20)
                            .foregroundStyle(copied == idea ? OnvoColor.accent : OnvoColor.textSecondary)
                    }
                    .padding(.horizontal, OnvoSpacing.lg)
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.row)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(tr("agents.start.copy"))
            }
        }
        .task(id: copied) {
            guard copied != nil, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            copied = nil
        }
    }

    private func copy(_ idea: String) {
        UIPasteboard.general.string = AgentWords.start(tr("agents.idea.\(idea).text"))
        Haptics.play(.success)
        copied = idea
        UIAccessibility.post(notification: .announcement, argument: tr("agents.start.copied"))
    }
}

#if DEBUG
#Preview("Agents") { NavigationStack { AgentsView() }.previewsApp() }
#endif
