import SwiftUI

/// Every build chat, newest first and grouped by day.
struct BuildSessionsView: View {
    @State private var search = ""
    @State private var chosen: BuildSession?
    @State private var isRenaming = false
    @State private var isDeleting = false
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    private var desk: BuildDesk { .of(app) }

    var body: some View {
        let desk = desk, board = ProjectBoard.of(app), groups = groups
        List {
            if !desk.sessions.isEmpty {
                SearchField(text: $search, prompt: tr("build.chats.search"))
                    .padding(.horizontal, OnvoSpacing.page).padding(.bottom, OnvoSpacing.xs)
                    .inboxListRow()
            }
            ForEach(groups, id: \.title) { group in
                Text(group.title).onvoFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.textSecondary)
                    .padding(.horizontal, OnvoSpacing.page).padding(.top, OnvoSpacing.lg).padding(.bottom, OnvoSpacing.xs)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .inboxListRow()
                ForEach(group.sessions) { session in
                    row(session, state: desk.state(of: session), project: session.game.flatMap(board.project))
                }
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .background(OnvoColor.canvas.ignoresSafeArea())
        .overlay { if groups.isEmpty { empty } }
        .refreshes { await desk.load() }
        .task { await desk.load() }
        .task { await board.load() }
        .navigationTitle(tr("build.chats.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.open(nil, in: .build) } label: { Label(tr("build.chats.new"), onvo: .compose) }.tint(OnvoColor.text)
            }
        }
        .managesBuildSession(chosen, desk: desk, isRenaming: $isRenaming, isDeleting: $isDeleting)
    }

    private func row(_ session: BuildSession, state: BuildSession.State, project: Project?) -> some View {
        let isOpen = router.splits(.build) && router.stacks[.build]!.detail.first == .buildChat(id: session.id)
        return Button { router.show(.buildChat(id: session.id)) } label: {
            BuildSessionRow(session: session, state: state, project: project)
                .padding(.horizontal, OnvoSpacing.page).padding(.vertical, OnvoSpacing.sm)
        }
        .buttonStyle(.row)
        .background(isOpen ? OnvoColor.fill : .clear)
        .inboxListRow()
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { delete(session) } label: { Label(tr("build.chat.delete"), onvo: .trash) }.tint(OnvoColor.danger)
            Button { rename(session) } label: { Label(tr("build.chat.rename"), onvo: .pencil) }.tint(.gray)
        }
        .contextMenu {
            Button { rename(session) } label: { Label(tr("build.chat.rename"), onvo: .pencil) }
            DangerButton(tr("build.chat.delete"), onvo: .trash) { delete(session) }
        }
    }

    private func rename(_ session: BuildSession) { chosen = session; isRenaming = true }
    private func delete(_ session: BuildSession) { chosen = session; isDeleting = true }

    @ViewBuilder
    private var empty: some View {
        if !desk.sessions.isEmpty {
            EmptyState(icon: .search, title: tr("build.chats.nothing"))
        } else if desk.isLoading {
            ProgressView()
        } else if let problem = desk.problem {
            EmptyState(icon: problem.isOffline ? .offline : .alert, title: tr("build.chats.failed")) {
                OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary, task: { await desk.load() })
            }
        } else {
            EmptyState(icon: .chats, title: tr("build.chats.empty.title"), message: tr("build.chats.empty.body")) {
                OnvoButton(tr("build.chats.new"), icon: .compose) { router.open(nil, in: .build) }
            }
        }
    }

    private struct Group { let title: String; let sessions: [BuildSession] }

    private var groups: [Group] {
        let wanted = search.trimmingCharacters(in: .whitespaces), calendar = Calendar.current, now = Date()
        let found = wanted.isEmpty ? desk.sessions : desk.sessions.filter { $0.title.localizedStandardContains(wanted) }
        var today: [BuildSession] = [], yesterday: [BuildSession] = [], week: [BuildSession] = [], older: [BuildSession] = []
        for session in found {
            let date = session.updated ?? .distantPast
            if calendar.isDateInToday(date) { today.append(session) }
            else if calendar.isDateInYesterday(date) { yesterday.append(session) }
            else if now.timeIntervalSince(date) < 7 * 86400 { week.append(session) }
            else { older.append(session) }
        }
        return [Group(title: tr("build.chats.today"), sessions: today), Group(title: tr("build.chats.yesterday"), sessions: yesterday),
                Group(title: tr("build.chats.week"), sessions: week), Group(title: tr("build.chats.older"), sessions: older)]
            .filter { !$0.sessions.isEmpty }
    }
}
