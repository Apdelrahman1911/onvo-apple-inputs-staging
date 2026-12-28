import SwiftUI

/// Plays stories full screen. Taps step, a held finger pauses, swipes change the story, close it
/// or open what people said about it.
struct StoryPlayer: View {
    let playback: StoryPlayback
    var panel: AppLink.StoryPanel?
    /// It shrinks back into the ring it came from. Without one it leaves at the bottom.
    let isFromRing: Bool
    let close: () -> Void

    @Environment(StoryTray.self) private var tray
    @Environment(AppModel.self) private var app
    @Environment(InviteBoard.self) private var invites
    @Environment(PlayCenter.self) private var play
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.layoutDirection) private var direction
    @State private var sheet: StorySheet?
    @State private var deleting: Story?
    @State private var blocking: Author?
    /// A question follows as soon as the sheet has gone.
    @State private var isAboutToAsk = false
    @State private var isHeld = false
    @State private var drag = CGSize.zero
    /// The person on the next side of the cube, while a finger turns it.
    @State private var beside: StorySide?
    /// The finger has let go, and the cube goes on to the next person.
    @State private var isTurning = false
    @State private var barHeight: CGFloat = 64
    @State private var now = Date.now
    @FocusState private var isWriting: Bool

    private var story: Story? { tray.story(playback.current) }
    private func isOwn(_ story: Story) -> Bool { story.user.id == app.status?.user.id }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(1 - pull * 0.9).ignoresSafeArea()
            GeometryReader { proxy in stage(StoryLayout(space: proxy.size, bar: barHeight)) }
                .ignoresSafeArea(.keyboard, edges: .bottom)
            if let story { bar(story) }
        }
        .modifier(StoryKeys(playback: playback, isOn: !isWriting && sheet == nil, close: leave))
        .accessibilityAction(.escape, leave)
        .modifier(StoryPauses(playback: playback, hasSheet: sheet != nil, asks: isAboutToAsk || deleting != nil || blocking != nil,
                              isWriting: isWriting, isHeld: isHeld, isDragged: drag != .zero))
        .task(id: playback.run) { await runDown() }
        .task(id: Visit(id: playback.current, isReady: playback.isReady)) { await visit() }
        .task(id: playback.current) { await waitForEnd() }
        .prefetchImages(neighbours, size: CGSize(width: 430, height: 764))
        .task(id: playback.upcoming.first) { await loadNextGame() }
        .onChange(of: playback.isOver) { _, isOver in if isOver { leave() } }
        // The player lies in the app, under this viewer.
        .onChange(of: play.stage == .fullScreen) { _, isOpen in if isOpen { close() } }
        // So does the question whether a game may take the place of the open room.
        .onChange(of: play.pendingSwitch != nil) { _, isAsking in if isAsking { close() } }
        // Sign-in is a sheet of the app, too, and it can not open over a cover.
        .onChange(of: app.router.sheet?.id) { _, id in if id != nil { close() } }
        .task { await openPanel() }
        .onDisappear { ScreenAwake.set(.story, false) }
        .onChange(of: playback.run.isOn, initial: true) { _, isOn in ScreenAwake.set(.story, isOn) }
        .sheet(item: $sheet) { StorySheetContent(sheet: $0, actions: actions) }
        .confirmsStoryDeletion($deleting, onStart: close)
        .confirmsBlock($blocking) { playback.next() }
        // An invitation that was ended or got a room is another story in the row.
        .onChange(of: playback.pauses.contains(.covered)) { _, isCovered in
            if !isCovered, let story, isOwn(story), story.game != nil { Task { await tray.refresh(.changed) } }
        }
    }

    // MARK: The card

    private func stage(_ layout: StoryLayout) -> some View {
        ZStack {
            ForEach(sides) { side in
                StoryCard(story: side.story, playback: playback, size: layout.card, isOwn: isOwn(side.story), isOver: isOver(side.story),
                          hidesControls: isHeld && !isVoiceOverOn, actions: actions)
                    .environment(\.layoutDirection, direction)
                    .modifier(StoryCube(turn: side.place - turn(layout.card.width)))
                    .allowsHitTesting(side.place == 0)
                    .accessibilityHidden(side.place != 0)
                    // A tap changes the picture at once. Only a swipe turns the cube.
                    .transition(side.place == 0 ? .opacity.animation(OnvoMotion.fade) : .identity)
            }
        }
        .frame(width: layout.card.width, height: layout.card.height)
        .modifier(StoryTouches(isOn: !isVoiceOverOn && !isTurning, isWriting: isWriting, drag: $drag, isHeld: $isHeld,
                               perform: { perform($0, width: layout.card.width) }))
        .onChange(of: drag.width) { _, width in lookBeside(width) }
        .task(id: drag == .zero) {
            guard drag == .zero, beside != nil, (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            beside = nil
        }
        .scaleEffect(1 - pull * 0.16)
        .offset(y: max(0, drag.height))
        // The finger is measured from the left in every language; the card keeps its own.
        .environment(\.layoutDirection, .leftToRight)
        .overlay { if layout.hasArrows { StoryArrows(playback: playback, width: layout.card.width) } }
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(maxHeight: .infinity, alignment: layout.hasArrows ? .center : .top)
        .padding(.bottom, barHeight)
    }

    /// How far it is pulled towards closing, from 0 to 1.
    private var pull: Double { min(max(Double(drag.height), 0) / 320, 1) }

    // MARK: The cube

    /// People stand next to each other like the sides of a cube.
    private var sides: [StorySide] {
        guard let story else { return [] }
        return [beside, StorySide(story: story, place: 0)].compactMap { $0 }.filter { $0.place == 0 || $0.id != story.id }
    }

    /// How far it is turned: 1 shows what was on the right, -1 what was on the left.
    private func turn(_ width: CGFloat) -> Double {
        guard drag.width != 0, width > 0, !UIAccessibility.isReduceMotionEnabled else { return 0 }
        let turn = min(max(-drag.width / width, -1), 1)
        // Where nobody follows, it gives way a little.
        return beside == nil ? turn * 0.2 : turn
    }

    private func lookBeside(_ width: CGFloat) {
        guard width != 0, !isTurning, !UIAccessibility.isReduceMotionEnabled else { return }
        let place: Double = width < 0 ? 1 : -1
        guard beside?.place != place else { return }
        beside = playback.person(way(toLeft: width < 0)).flatMap(tray.story).map { StorySide(story: $0, place: place) }
    }

    /// The next person comes from the side where a line ends.
    private func way(toLeft: Bool) -> StoryPlayback.Direction { toLeft == (direction == .leftToRight) ? .forward : .back }

    private func turn(toLeft: Bool, width: CGFloat) {
        let change = { if way(toLeft: toLeft) == .forward { playback.nextPerson() } else { playback.previousPerson() } }
        guard beside?.place == (toLeft ? 1 : -1) else {
            return withOnvoAnimation {
                drag = .zero
                change()
            }
        }
        isTurning = true
        withAnimation(OnvoMotion.layout) { drag.width = toLeft ? -width : width } completion: {
            // The side that is in front now is the same view as before. Only its number changes.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                change()
                drag = .zero
                beside = nil
                isTurning = false
            }
        }
    }

    private func bar(_ story: Story) -> some View {
        StoryBar(story: story, isOwn: isOwn(story), isOver: isOver(story), playback: playback, isWriting: $isWriting, actions: actions)
            .id(story.user.id)
            .frame(maxWidth: 560)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                // The card keeps its size while somebody writes a long answer.
                if !isWriting { barHeight = max(64, height) }
            }
            .opacity(isHeld && !isVoiceOverOn ? 0 : 1 - pull * 2)
            .onvoAnimation(OnvoMotion.fade, value: isHeld)
    }

    private func isOver(_ story: Story) -> Bool { tray.gone.contains(story.id) || story.hasEnded(at: now) }

    // MARK: Actions

    private var actions: StoryActions {
        StoryActions(
            open: { next in sheet = next },
            profile: { if let user = story?.user { app.router.open(.profile(user)) } },
            delete: { afterSheet { deleting = $0 } },
            block: { afterSheet { blocking = $0.user } },
            asMember: asMember,
            close: leave)
    }

    /// An alert can not open while a sheet is still leaving.
    private func afterSheet(_ action: @escaping (Story) -> Void) {
        guard let story else { return }
        // Without a pause the next story could come in between.
        isAboutToAsk = true
        sheet = nil
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            action(story)
            isAboutToAsk = false
        }
    }

    /// A guest signs in and comes back to this story.
    private func asMember(_ action: @escaping () -> Void) {
        guard !app.isMember else { return action() }
        let router = app.router
        var target = StoryTarget(id: playback.current, order: playback.order)
        // Whoever wanted to say something finds the field open again.
        if case .comments = sheet { target.panel = .comments }
        router.asMember(.react) { router.show(story: target) }
        close()
    }

    private func perform(_ touch: StoryTouch, width: CGFloat) {
        switch touch {
        case .tapped where isWriting: isWriting = false
        case .tapped(let fraction):
            // The side where a line begins leads back.
            let place = direction == .rightToLeft ? 1 - fraction : fraction
            if place < 0.35 { playback.back() } else { playback.next() }
        case .swiped(let toLeft): turn(toLeft: toLeft, width: width)
        case .down: leave()
        case .up:
            // The author can still look at what came of a story that has ended.
            guard let story, isOwn(story) || !isOver(story) else { return }
            sheet = isOwn(story) ? .activity(story, .viewers) : .comments(story)
        }
    }

    private func leave() {
        guard !isFromRing, drag.height > 0 else { return close() }
        // Goes on in the direction of the finger. The system would slide it down from the top.
        withAnimation(OnvoMotion.control) { drag.height = 1100 } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { close() }
        }
    }

    private func openPanel() async {
        // A sheet can only open once the viewer stands still.
        guard let panel, (try? await Task.sleep(for: .milliseconds(450))) != nil,
              let story, isOwn(story) || !isOver(story) else { return }
        switch panel {
        case .comments: sheet = .comments(story)
        case .viewers: if isOwn(story) { sheet = .activity(story, .viewers) }
        case .likes: if isOwn(story) { sheet = .activity(story, .likes) }
        }
    }

    // MARK: Time

    private func runDown() async {
        guard playback.run.isOn else { return }
        guard (try? await Task.sleep(for: .seconds(playback.remaining))) != nil else { return }
        playback.next()
    }

    private struct Visit: Equatable { let id: String; let isReady: Bool }

    /// A glance while stepping through does not count as seen.
    private func visit() async {
        guard playback.isReady, let story, !isOwn(story), !isOver(story),
              (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
        tray.saw(story.id, tells: app.isMember)
    }

    private func waitForEnd() async {
        now = .now
        guard let end = story?.expiresAt, end > now else { return }
        guard (try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow + 0.1))) != nil else { return }
        now = .now
    }

    private var neighbours: [String?] {
        (playback.upcoming + [playback.previous].compactMap { $0 }).map { id in
            tray.story(id).flatMap { StoryPicture($0, game: nil, guestAvatar: app.status?.guestAvatarUrl).address }
        }
    }

    private func loadNextGame() async {
        guard let id = playback.upcoming.first, let game = tray.story(id)?.anyGame else { return }
        await invites.games.load(game.id)
    }
}

/// What the parts of the viewer can ask for.
struct StoryActions {
    let open: (StorySheet) -> Void
    let profile: () -> Void
    let delete: () -> Void
    let block: () -> Void
    let asMember: (@escaping () -> Void) -> Void
    let close: () -> Void
}

/// The card is 9:16, or as tall as the screen allows.
struct StoryLayout: Equatable {
    let card: CGSize
    /// There is room next to the card, on iPad.
    let hasArrows: Bool

    init(space: CGSize, bar: CGFloat) {
        let height = max(1, space.height - bar)
        let tall = max(1, space.width) * 16 / 9
        if tall <= height {
            card = CGSize(width: max(1, space.width), height: tall)
        } else if space.width < 560 {
            // On a short phone the picture loses a little at the top, not the card its width.
            card = CGSize(width: max(1, space.width), height: height)
        } else {
            card = CGSize(width: height * 9 / 16, height: height)
        }
        hasArrows = space.width - card.width > 200
    }
}

#if DEBUG
#Preview("Viewer") {
    let app = AppModel()
    let ids = StorySamples.stories.map(\.id)
    StoryPlayer(playback: StoryPlayback(order: ids, start: ids[0]), isFromRing: false, close: {})
        .environment(StorySamples.tray(app.api))
        .roomPreviewSetting()
}
#endif
