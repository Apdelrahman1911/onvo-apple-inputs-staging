import SwiftUI

/// What can be done about the story, under the card: answer and like, or see who did.
struct StoryBar: View {
    let story: Story
    let isOwn: Bool
    let isOver: Bool
    let playback: StoryPlayback
    @FocusState.Binding var isWriting: Bool
    let actions: StoryActions
    @Environment(AppModel.self) private var app
    @Environment(StoryTray.self) private var tray
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        content
            .foregroundStyle(.white)
            .padding(.horizontal, OnvoSpacing.md)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64)
            .keepsKeyboard()
    }

    @ViewBuilder
    private var content: some View {
        if isOver {
            HStack(spacing: 0) {
                // Its author can still read what came of it.
                if isOwn { viewers }
                Spacer(minLength: OnvoSpacing.sm)
                OnvoButton(tr("common.close"), kind: .secondary, action: actions.close)
                Spacer(minLength: OnvoSpacing.sm)
                if isOwn { comments }
            }
        } else if isOwn {
            HStack(spacing: 0) {
                viewers
                Spacer(minLength: OnvoSpacing.sm)
                like
                share
                comments
            }
        } else if app.isMember {
            HStack(alignment: .bottom, spacing: 0) {
                StoryReplyField(story: story, playback: playback, isWriting: $isWriting)
                if !isWriting {
                    HStack(spacing: 0) {
                        like
                        share
                        comments
                    }
                    .padding(.leading, OnvoSpacing.xs)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
            .onvoAnimation(OnvoMotion.control, value: isWriting)
        } else {
            guest
        }
    }

    private var guest: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.sm)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.sm))
        return layout {
            Text(tr("stories.guest.prompt"))
                .onvoFont(.meta)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                OnvoButton(tr("auth.login.submit"), size: .small) { actions.asMember {} }
                share
                comments
            }
        }
    }

    // MARK: Buttons

    /// The number is there from the first look on, also when it is still zero.
    private var viewers: some View {
        StoryCount(icon: .eye, count: story.views, label: tr("stories.activity.a11y.viewers", ["count": story.views])) {
            actions.open(.activity(story, .viewers))
        }
    }

    private var like: some View {
        HStack(spacing: 0) {
            IconButton(.heart, label: tr(story.liked ? "stories.like.undo" : "stories.like"), isOn: story.liked, tint: OnvoColor.heart,
                       size: 44, action: toggleLike)
                .symbolBounce(story.liked)
            if story.likes > 0 {
                if isOwn {
                    Button { actions.open(.activity(story, .likes)) } label: { likes.frame(minHeight: OnvoSize.touch).contentShape(Rectangle()) }
                        .buttonStyle(.pressable)
                } else {
                    likes
                }
            }
        }
    }

    private var likes: some View {
        Text(verbatim: OnvoFormat.compact(story.likes))
            .onvoLabelFont(.label, weight: .semibold)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(story.likes)))
            .onvoAnimation(OnvoMotion.control, value: story.likes)
            .padding(.trailing, 6)
            .accessibilityLabel(tr("stories.like.a11y.count", ["count": story.likes]))
    }

    private var share: some View {
        IconButton(.share, label: tr("stories.viewer.share"), size: 44) { actions.open(.share(story)) }
    }

    private var comments: some View {
        IconButton(.comment, label: tr("stories.comments"), size: 44) { actions.open(.comments(story)) }
    }

    private func toggleLike() {
        guard NetworkStatus.shared.isOnline else { return app.toasts.error(tr("stories.viewer.offlineAction")) }
        Haptics.play(.tap)
        tray.setLiked(!story.liked, story.id) { [toasts = app.toasts] error in
            toasts.error(tr((error as? APIError)?.httpStatus == 429 ? "toast.rateLimited" : "stories.like.error"))
        }
    }
}

/// An icon with a number that opens a list.
private struct StoryCount: View {
    let icon: OnvoIcon
    let count: Int
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Icon(icon, size: 24)
                Text(verbatim: OnvoFormat.compact(count))
                    .onvoLabelFont(.label, weight: .semibold)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(count)))
            }
            .padding(.horizontal, OnvoSpacing.sm)
            .frame(minHeight: OnvoSize.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
    }
}

private extension View {
    /// A like that turns on jumps a little.
    func symbolBounce(_ isOn: Bool) -> some View { modifier(LikeBounce(isOn: isOn)) }
}

private struct LikeBounce: ViewModifier {
    let isOn: Bool
    @State private var isLarge = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isLarge ? 1.22 : 1)
            .onChange(of: isOn) { _, isOn in
                guard isOn, !UIAccessibility.isReduceMotionEnabled else { return }
                withAnimation(OnvoMotion.control) { isLarge = true } completion: {
                    withAnimation(OnvoMotion.pop) { isLarge = false }
                }
            }
    }
}
