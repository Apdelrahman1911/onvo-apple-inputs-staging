import MindwireChatKit
import SwiftUI

/// One build chat: the talk with the AI, its steps, its questions, and the versions it hands in.
struct BuildChatView: View {
    let id: String
    @Environment(AppModel.self) private var app

    var body: some View {
        let desk = BuildDesk.of(app)
        Group {
            if let session = desk.session(id) {
                BuildChatPage(desk: desk, session: session, chat: desk.chat(for: session)).id(id)
            } else if desk.isLoading || desk.access == .unknown && desk.problem == nil {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyState(icon: desk.problem?.isOffline == true ? .offline : .chats, title: tr("build.chat.missing")) {
                    OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary, task: { await desk.load() })
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .composerReplacesTabs()
        .task { if desk.session(id) == nil { await desk.load() } }
    }
}

private struct BuildChatPage: View {
    let desk: BuildDesk
    let session: BuildSession
    let chat: ChatSession
    @State private var isRenaming = false
    @State private var isDeleting = false
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(MembershipStore.self) private var membership
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    private var board: ProjectBoard { .of(app) }
    private var project: Project? { session.game.flatMap(board.project) }

    var body: some View {
        page
            .toolbar { toolbar }
            .barTitle(session.title, subtitle: BuildStateText.line(of: session, state: desk.state(of: session), project: project))
            .task { await chat.connect() }
            .task { await board.load() }
            .onAppear { desk.opened(session.id) }
            .onDisappear { desk.closed(session.id) }
            .onChange(of: phase) { _, phase in
                if phase == .active, chat.needsReconnect { Task { await chat.connect() } }
            }
            .onChange(of: session.version) { _, version in
                if version != nil { Haptics.play(.success) }
                Task { await board.refresh() }
            }
            .onChange(of: chat.pendingPrompts.count) { old, new in if new > old { Haptics.play(.warning) } }
            // The plan has ended since this chat was started: the way on is the offer, and not the error.
            .onChange(of: chat.error) { _, error in
                if error != nil, !membership.isCreator, NetworkStatus.shared.isOnline { router.present(.membership(MembershipFocus(topic: .builder))) }
            }
            .managesBuildSession(session, desk: desk, isRenaming: $isRenaming, isDeleting: $isDeleting, onDeleted: leave)
    }

    private var page: some View {
        MindwireChatKit.ChatView(session: chat, agent: agent, manageConnection: false)
            .toolRenderer("games_stage") { [app] in BuildVersionCard(context: $0, app: app) }
            .toolRenderer("games_reuse_build") { [app] in BuildVersionCard(context: $0, app: app) }
            .chatFollowUps(followUps)
            .onChatLink { [app] link in
                if case .web(let url) = link { app.router.present(.page(url)) }
            }
            .buildChatLook()
    }

    private var followUps: [String] {
        guard session.version != nil else { return [] }
        return ["harder", "friends", "look", "sound"].map { tr("build.next." + $0) }
    }

    private func leave() {
        if !router.clear(.buildChat(id: session.id)) { dismiss() }
    }

    private var agent: ChatAgent {
        ChatAgent(name: "ONVO", avatar: Image(onvo: .hammer), greeting: tr("studio.create.headline"),
                  suggestions: IdeaPreset.allCases.prefix(3).map { tr($0.textKey) },
                  placeholder: tr(session.version == nil ? "build.chat.placeholder" : "build.chat.placeholder.change"))
    }

    @ViewBuilder
    private var menu: some View {
        Button { isRenaming = true } label: { Label(tr("build.chat.rename"), onvo: .pencil) }
        if let project {
            Button { router.open(.project(ProjectTarget(id: project.id))) } label: {
                Label(tr("studio.build.manage"), onvo: .sliders)
            }
        }
        Section { DangerButton(tr("build.chat.delete"), onvo: .trash) { isDeleting = true } }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let version = session.version, let game = session.game {
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await BuildPlay(app: app).play(game, version: version) } } label: {
                    Label(tr("studio.project.preview"), onvo: .play, filled: true)
                }
                .tint(OnvoColor.text)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu { menu } label: { Label(tr("inbox.list.options"), onvo: .more) }.tint(OnvoColor.text)
        }
    }
}

/// What a chat is doing, in one line.
@MainActor
enum BuildStateText {
    static func line(of session: BuildSession, state: BuildSession.State, project: Project?) -> String {
        switch state {
        case .working: return tr("build.state.working")
        case .waiting: return tr("build.state.waiting")
        case .failed: return tr("build.state.failed")
        case .ready: return tr("build.state.ready", ["version": session.version ?? 1])
        case .idle:
            guard let version = session.version else { return tr("build.state.idea") }
            let facts = [project.map { StudioText.title($0) }, tr("build.state.version", ["version": version])]
            return facts.compactMap { $0 }.joined(separator: " · ")
        }
    }
}

/// Starts one version in private. It can be so new that the list of games does not know it.
@MainActor
struct BuildPlay {
    let app: AppModel

    func play(_ game: String, version: Int) async {
        let board = ProjectBoard.of(app)
        do {
            ProjectPlayer(app: app).play(try await ProjectModel(game, board: board).build(version), of: board.project(game))
        } catch {
            guard let failure = ProjectFailure(error) else { return }
            app.toasts.error(tr(failure == .offline ? failure.key : "studio.preview.failed"))
        }
    }
}
