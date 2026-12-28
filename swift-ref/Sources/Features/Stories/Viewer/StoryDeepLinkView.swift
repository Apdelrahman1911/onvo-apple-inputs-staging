import SwiftUI

/// What the shell opens for a story: from a ring, a link or an alert. It finds the story and
/// what plays after it, and says so when there is none.
struct StoryDeepLinkView: View {
    let storyId: String
    @Environment(AppRouter.self) private var router
    @Environment(AppModel.self) private var app
    @Environment(StoryTray.self) private var tray
    @Environment(Relationships.self) private var people
    /// The router forgets the target when the viewer closes, a moment before it is gone.
    @State private var target: StoryTarget?
    @State private var door: StoryDoor.Place?
    @State private var playback: StoryPlayback?
    @State private var problem: StoryLoadProblem?
    /// Tells this viewer from the one it may replace.
    @State private var viewer = UUID()

    init(storyId: String) {
        self.storyId = storyId
        _door = State(initialValue: StoryDoor.place)
    }

    private var known: StoryTarget { target ?? router.story ?? StoryTarget(id: storyId) }

    var body: some View {
        ZStack {
            if let playback {
                StoryPlayer(playback: playback, panel: known.panel, isFromRing: hasZoom, close: close)
            } else if let problem {
                StoryUnavailable(problem: problem, retry: { Task { await load() } }, signIn: signIn, close: close)
            } else {
                ProgressView().tint(.white).controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.ignoresSafeArea())
                    .overlay(alignment: .topTrailing) {
                        IconButton(.close, label: tr("stories.viewer.close"), surface: .clearGlass, action: close)
                            .padding(OnvoSpacing.md)
                    }
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .presentationBackground(Color.clear)
        .opensFromRing(ring, door)
        .accessibilityAction(.escape, close)
        .onAppear {
            target = known
            StoryDoor.forget()
            tray.startWatching(viewer)
        }
        .onDisappear { tray.stopWatching(viewer) }
        .task { await load() }
    }

    private var hasZoom: Bool {
        if #available(iOS 18.0, *) { door != nil && ring != nil } else { false }
    }

    /// The viewer returns to the ring of whoever is on screen.
    private var ring: String? {
        let person = tray.story(playback?.current ?? known.id)?.user.id
        return person.flatMap { door?.people.contains($0) == true ? $0 : nil }
    }

    private func close() { router.story = nil }

    private func signIn() {
        let target = known
        router.asMember(.general) { [router] in router.show(story: target) }
        router.story = nil
    }

    private func load() async {
        guard playback == nil else { return }
        problem = nil
        let target = known
        do {
            let opening = try await tray.opening(target.id, order: target.order)
            let story = opening.story
            let me = app.status?.user.id
            // The address names somebody else, or the time of the story is over.
            guard isOwner(target.owner, of: story), !tray.isOver(story) || story.user.id == me,
                  !people.blocked.contains(story.user.id) else { return problem = .unavailable }
            start(opening)
        } catch {
            guard let error = APIError.shown(error) else { return }
            problem = error.httpStatus == 404 ? .unavailable : NetworkStatus.shared.isOnline ? .failed : .offline
        }
    }

    /// Alerts carry the own name, also for an answer below the story of somebody else.
    private func isOwner(_ owner: String?, of story: Story) -> Bool {
        guard let owner = owner?.lowercased() else { return true }
        return owner == story.user.username.lowercased() || owner == app.status?.user.username?.lowercased()
    }

    private func start(_ opening: StoryOpening) {
        let owners = Dictionary(opening.order.compactMap { id in tray.story(id).map { (id, $0.user.id) } }) { first, _ in first }
        let playback = StoryPlayback(order: opening.order, start: opening.story.id, person: { owners[$0] ?? $0 })
        playback.skips = { [tray, people] id in
            guard let story = tray.story(id) else { return true }
            return tray.isOver(story) || people.blocked.contains(story.user.id)
        }
        playback.isSeen = { [tray] in tray.story($0)?.seen ?? false }
        self.playback = playback
    }
}

enum StoryLoadProblem { case unavailable, failed, offline }

/// A link that leads nowhere says so. It never closes without a word.
private struct StoryUnavailable: View {
    let problem: StoryLoadProblem
    let retry: () -> Void
    let signIn: () -> Void
    let close: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView {
            Group {
                switch problem {
                case .unavailable:
                    EmptyState(icon: .clock, title: tr("stories.viewer.unavailable"), message: tr("stories.viewer.unavailableBody")) {
                        VStack(spacing: OnvoSpacing.sm) {
                            // It may be for followers only, and those have an account.
                            if !app.isMember { OnvoButton(tr("auth.login.submit"), action: signIn) }
                            OnvoButton(tr("common.close"), kind: app.isMember ? .secondary : .plain, action: close)
                        }
                    }
                case .failed:
                    EmptyState(art: .broken, title: tr("stories.viewer.loadError")) { again }
                case .offline:
                    EmptyState(art: .offline, title: tr("stories.viewer.offline"), message: tr("stories.viewer.offlineBody")) { again }
                }
            }
            .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height * 0.9 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.black.ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            IconButton(.close, label: tr("stories.viewer.close"), surface: .clearGlass, action: close).padding(OnvoSpacing.md)
        }
    }

    private var again: some View { OnvoButton(tr("stories.viewer.retry"), icon: .refresh, action: retry) }
}
