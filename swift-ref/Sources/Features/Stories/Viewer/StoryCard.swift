import SwiftUI

/// One story: the picture, who shared it, the words, and the game with its live state.
struct StoryCard: View {
    let story: Story
    let playback: StoryPlayback
    let size: CGSize
    let isOwn: Bool
    let isOver: Bool
    /// While a finger is held, only the picture is there.
    let hidesControls: Bool
    let actions: StoryActions
    @Environment(AppModel.self) private var app
    @Environment(InviteBoard.self) private var invites
    @State private var hasNoArt = false
    @State private var attempt = 0

    private var game: GameRef? { story.anyGame }

    var body: some View {
        StoryArtwork(picture: StoryPicture(story, game: game.flatMap { invites.games.game($0.id) }, guestAvatar: app.status?.guestAvatarUrl),
                     size: size, onReady: {
                         // It may load by itself after a while.
                         hasNoArt = false
                         playback.ready(story.id)
                     }, onFailure: {
                         hasNoArt = true
                         playback.ready(story.id)
                     })
            .id(attempt)
            .overlay { StoryShade(hasWords: !story.words.text.isEmpty || game != nil || isOver) }
            .overlay { StoryTapArea().modifier(StoryElement(story: story, playback: playback, isOwn: isOwn, isOver: isOver, actions: actions)) }
            .overlay {
                VStack(spacing: 0) {
                    StoryHeader(story: story, playback: playback, isOwn: isOwn, isOver: isOver, actions: actions)
                    Spacer(minLength: OnvoSpacing.md)
                    if hasNoArt, !isOver {
                        failure
                        Spacer(minLength: OnvoSpacing.md)
                    }
                    if isOver { ended } else { words }
                }
                .opacity(hidesControls ? 0 : 1)
                .onvoAnimation(OnvoMotion.fade, value: hidesControls)
            }
            .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
            .overlay { RoundedRectangle.onvo(OnvoRadius.card).strokeBorder(.white.opacity(0.08), lineWidth: 0.5).allowsHitTesting(false) }
            .foregroundStyle(.white)
    }

    private var words: some View {
        VStack(spacing: OnvoSpacing.lg) {
            if !story.words.text.isEmpty {
                StoryWords(text: story.words.text, isAlone: story.game == nil && hasNoPicture)
            }
            if let game {
                GameShareCard(ref: game, source: story.game == nil ? nil : .story(story.id), size: .story, createdAt: RelativeTime.date(from: story.createdAt),
                              author: story.user, onSheet: { playback.set(.covered, $0) })
                    // The button of the card must stay on the screen, whatever the words need.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .layoutPriority(1)
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.bottom, OnvoSpacing.xl)
    }

    private var failure: some View {
        VStack(spacing: OnvoSpacing.sm) {
            Text(tr("stories.viewer.imageError")).onvoFont(.meta).foregroundStyle(.white.opacity(0.76))
            OnvoButton(tr("stories.viewer.retry"), icon: .refresh, kind: .glass, size: .small) {
                hasNoArt = false
                attempt += 1
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, OnvoSpacing.page)
    }

    private var hasNoPicture: Bool { !story.hasPicture(guestAvatar: app.status?.guestAvatarUrl) }

    private var ended: some View {
        VStack(spacing: OnvoSpacing.sm) {
            Icon(.clock, size: 28)
            Text(tr("stories.viewer.ended")).onvoFont(.headline).multilineTextAlignment(.center)
        }
        .padding(OnvoSpacing.xl)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear { UIAccessibility.post(notification: .announcement, argument: tr("stories.viewer.ended")) }
    }
}

/// The caption, large when it is short. A long one scrolls instead of covering the picture.
struct StoryWords: View {
    let text: String
    var isAlone = false
    @ScaledMetric(relativeTo: .title2) private var tallest: CGFloat = 210

    private var style: OnvoTextStyle {
        switch text.count {
        case ..<60: isAlone ? .largeTitle : .title
        case ..<140: .title2
        default: .headline
        }
    }

    var body: some View {
        // About seven lines. What fits is a plain text, so that taps reach the picture under it.
        ViewThatFits(in: .vertical) {
            words.allowsHitTesting(false)
            ScrollView { words.padding(.vertical, OnvoSpacing.xs) }
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
        }
        .frame(maxHeight: tallest)
        // The picture reads them out.
        .accessibilityHidden(true)
    }

    private var words: some View {
        Text(verbatim: text)
            .onvoFont(style, weight: .semibold)
            .multilineTextAlignment(.center)
            .shadow(color: .black.opacity(0.5), radius: 8, y: 1)
            .autoDirection(text)
            .frame(maxWidth: .infinity)
    }
}

/// Keeps white text readable on any picture. Where there is none, the picture stays as it was made.
struct StoryShade: View {
    let hasWords: Bool

    var body: some View {
        ZStack {
            LinearGradient(stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.2)],
                           startPoint: .top, endPoint: .bottom)
            if hasWords {
                LinearGradient(stops: [.init(color: .black.opacity(0.78), location: 0), .init(color: .black.opacity(0.27), location: 0.27),
                                       .init(color: .clear, location: 0.55)], startPoint: .bottom, endPoint: .top)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The picture for VoiceOver: what it is, and every way to move on from it.
private struct StoryElement: ViewModifier {
    let story: Story
    let playback: StoryPlayback
    let isOwn: Bool
    let isOver: Bool
    let actions: StoryActions
    @Environment(InviteBoard.self) private var invites

    func body(content: Content) -> some View {
        content
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue([story.words.text, position].filter { !$0.isEmpty }.joined(separator: "\n"))
            .accessibilityAddTraits(.isImage)
            .accessibilityAdjustableAction { $0 == .increment ? playback.next() : playback.back() }
            .accessibilityActions {
                // The author can still read what came of it.
                if isOwn || !isOver {
                    Button(tr("stories.viewer.a11y.commentsAction")) { actions.open(.comments(story)) }
                    if isOwn { Button(tr("stories.viewer.a11y.activityAction")) { actions.open(.activity(story, .viewers)) } }
                }
                Button(tr("stories.viewer.close"), action: actions.close)
            }
    }

    private var label: String {
        guard let game = story.anyGame else { return tr("stories.viewer.a11y.photo", ["name": story.user.name]) }
        let title = invites.games.game(game.id)?.title ?? game.title ?? ""
        return tr("stories.viewer.a11y.game", ["game": title, "name": story.user.name])
    }

    private var position: String {
        playback.series.count > 1 ? tr("stories.viewer.position", ["n": playback.placeInSeries + 1, "total": playback.series.count]) : ""
    }
}
