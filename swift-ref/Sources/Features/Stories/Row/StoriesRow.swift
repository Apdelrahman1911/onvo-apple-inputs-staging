import SwiftUI

/// The stories at the top of Home: the own ring first, then one for each person.
struct StoriesRow: View {
    @Environment(StoryTray.self) private var tray
    @Environment(AppModel.self) private var app
    @Environment(Relationships.self) private var people
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var door
    @State private var reported: Story?
    @State private var blocking: Author?
    @State private var sharing: Story?

    private var me: String? { app.isMember ? app.status?.user.id : nil }
    private var rings: StoryRings { tray.rings(me: me, blocked: people.blocked) }

    var body: some View {
        // Also there without a ring in it, or nothing would ever load them.
        VStack(spacing: 0) { content }
            .onvoAnimation(OnvoMotion.layout, value: rings.others.map(\.id))
            .task { await tray.refresh() }
            .task(id: tray.nextTurn) { await tray.keepUp() }
            .onChange(of: phase) { _, phase in
                switch phase {
                case .active: Task { tray.prune(); await tray.refresh() }
                case .background: sendViews()
                default: break
                }
            }
            // Following brings stories, and blocking takes them away.
            .onChange(of: app.relationshipRevision) { Task { await tray.refresh(.changed) } }
            .onChange(of: people.blocked) { Task { await tray.refresh(.changed) } }
            .sheet(item: $reported) { ReportSheet(target: ReportTarget(kind: .story, id: $0.id)) }
            .sheet(item: $sharing) { StoryShareSheet(story: $0) }
            .confirmsBlock($blocking)
    }

    @ViewBuilder
    private var content: some View {
        // A guest has nothing to add, so an empty row says nothing to them.
        if app.isMember || !rings.others.isEmpty || (tray.stories.value == nil && tray.stories.error == nil) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: OnvoSpacing.sm) {
                    if app.isMember {
                        OwnStoryRing(person: rings.own, door: door, share: { sharing = $0 }, open: open)
                    }
                    others
                }
                .padding(.vertical, OnvoSpacing.xs)
            }
            .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
            // Nobody has to read what the faces say. VoiceOver jumps from heading to heading.
            .background(alignment: .topLeading) {
                Color.clear.frame(width: 1, height: 1)
                    .accessibilityElement()
                    .accessibilityLabel(tr("stories.row.title"))
                    .accessibilityAddTraits(.isHeader)
            }
            // Watching goes on without a network.
            .prefetchImages(rings.others.prefix(10).map(\.start.imageUrl), size: CGSize(width: 390, height: 693))
        }
    }

    @ViewBuilder
    private var others: some View {
        switch tray.stories {
        case .idle, .loading:
            HStack(alignment: .top, spacing: OnvoSpacing.sm) {
                ForEach(0..<5, id: \.self) { _ in
                    VStack(spacing: OnvoSpacing.sm) {
                        SkeletonCircle(size: 72)
                        SkeletonLine(width: 48, height: 10)
                    }
                    .frame(width: 76)
                }
            }
            .skeleton()
        case .failed:
            if app.isMember { failure }
        case .loaded where rings.others.isEmpty:
            if rings.own == nil, app.isMember, !tray.publisher.isBusy { first }
        case .loaded:
            ForEach(rings.others) { person in
                PersonStoryRing(person: person, door: door, open: open, profile: { app.router.open(.profile(person.user)) },
                                report: report, block: { block(person.user) })
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
            }
        }
    }

    /// The whole text is a button, because the own ring next to it does the same.
    private var first: some View {
        Button { app.router.present(.composeStory(StoryDraft())) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("stories.row.firstTitle")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                Text(tr("stories.row.firstBody")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: 230, minHeight: 72, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityHint(tr("stories.row.a11y.addHint"))
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            Text(tr("stories.row.loadError")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            OnvoButton(tr("stories.viewer.retry"), icon: .refresh, kind: .secondary, size: .small, task: {
                await tray.refresh(.changed)
            })
        }
        .frame(maxWidth: 230, minHeight: 72, alignment: .leading)
    }

    // MARK: Actions

    private func open(_ person: StoryPerson) {
        let rings = rings
        let isOwn = person.id == rings.own?.id
        StoryDoor.leave(.init(namespace: door, people: Set(rings.others.map(\.id) + [rings.own?.id].compactMap { $0 })))
        app.router.show(story: StoryTarget(id: isOwn ? person.stories[0].id : person.start.id,
                                           order: rings.order(from: person), owner: person.user.username))
    }

    private func report(_ story: Story) {
        app.router.asMember(.react) { reported = story }
    }

    private func block(_ user: Author) {
        app.router.asMember(.react) { blocking = user }
    }

    /// What was seen just before the app was left still counts.
    private func sendViews() {
        guard !tray.views.isIdle else { return }
        let time = PublishTime()
        Task {
            await tray.views.finish()
            time.end()
        }
    }
}

#if DEBUG
#Preview("Stories") {
    let app = AppModel()
    StoriesRow()
        .environment(StorySamples.tray(app.api))
        .roomPreviewSetting()
}
#endif
