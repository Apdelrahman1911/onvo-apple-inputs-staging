import SwiftUI

/// Reply, repost, like, share and save, spread over the column of the words.
struct PostActions: View {
    let post: Message
    private var commands = PostCommands()
    @Environment(\.dynamicTypeSize) private var textSize

    init(post: Message) { self.post = post }

    var body: some View {
        if textSize.isAccessibilitySize {
            FlowLayout(spacing: OnvoSpacing.xl, lineSpacing: 0) {
                leading
                trailing
            }
        } else {
            HStack(spacing: 0) {
                PostActionButton(icon: .comment, label: tr("post.reply"), count: post.counts.replies) { commands.reply(post) }
                Spacer(minLength: OnvoSpacing.xs)
                if post.canRepost {
                    RepostButton(post: post)
                    Spacer(minLength: OnvoSpacing.xs)
                }
                LikeButton(post: post)
                Spacer(minLength: OnvoSpacing.xs)
                HStack(spacing: OnvoSpacing.lg) { trailing }
            }
        }
    }

    @ViewBuilder
    private var leading: some View {
        PostActionButton(icon: .comment, label: tr("post.reply"), count: post.counts.replies) { commands.reply(post) }
        if post.canRepost { RepostButton(post: post) }
        LikeButton(post: post)
    }

    @ViewBuilder
    private var trailing: some View {
        if post.canRepost {
            PostActionButton(icon: .share, label: tr("post.share")) { commands.share(post) }
        }
        // Replies are not saved. One that was saved earlier can still be taken off the list.
        if !post.isComment || commands.isOn(.save, post) { SaveButton(post: post) }
    }
}

/// The same five in the thread of a post, spread over the width. Their numbers stand above them.
struct PostPageActions: View {
    let post: Message
    /// Wakes the field below.
    let onReply: () -> Void
    private var commands = PostCommands()

    init(post: Message, onReply: @escaping () -> Void) {
        self.post = post
        self.onReply = onReply
    }

    var body: some View {
        HStack(spacing: 0) {
            PostActionButton(icon: .comment, label: tr("post.reply"), look: .page, action: onReply)
            Spacer(minLength: 0)
            if post.canRepost {
                RepostButton(post: post, look: .page)
                Spacer(minLength: 0)
            }
            LikeButton(post: post, look: .page)
            Spacer(minLength: 0)
            SaveButton(post: post, look: .page)
            if post.canRepost {
                Spacer(minLength: 0)
                PostActionButton(icon: .share, label: tr("post.share"), look: .page) { commands.share(post) }
            }
        }
        .padding(.horizontal, OnvoSpacing.sm)
    }
}

enum PostActionLook {
    /// With its number beside it.
    case card
    /// Larger, with the number somewhere else.
    case page
    /// Small, with the number below it.
    case reply

    var icon: CGFloat {
        switch self {
        case .card: 20
        case .page: 23
        case .reply: 18
        }
    }
}

/// An icon and its number, 44 points high without pushing the row apart.
struct PostActionButton: View {
    let icon: OnvoIcon
    let label: String
    var count = 0
    var tint: Color?
    var isOn = false
    var look = PostActionLook.card
    let action: () -> Void

    var body: some View {
        Button(action: action) { PostActionLabel(icon: icon, count: count, tint: tint, isOn: isOn, look: look) }
            .buttonStyle(PressableButtonStyle(scale: 0.9))
            .accessibilityLabel(label)
            .accessibilityValue(count > 0 ? OnvoFormat.grouped(count) : "")
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct PostActionLabel: View {
    let icon: OnvoIcon
    let count: Int
    var tint: Color?
    let isOn: Bool
    var look = PostActionLook.card
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let layout = look == .reply ? AnyLayout(VStackLayout(spacing: 1)) : AnyLayout(HStackLayout(spacing: 5))
        layout {
            Icon(icon, filled: isOn, size: look.icon, relativeTo: .footnote)
                .phaseAnimator([1, 1.24, 1], trigger: isOn) { icon, scale in
                    icon.scaleEffect(isOn && !reduceMotion ? scale : 1)
                } animation: { _ in OnvoMotion.control }
            if count > 0, look != .page {
                Text(verbatim: OnvoFormat.compact(count))
                    .onvoLabelFont(look == .reply ? .caption : .meta)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(count)))
                    .fixedSize()
            }
        }
        .foregroundStyle(isOn ? tint ?? OnvoColor.accent : OnvoColor.textSecondary)
        .onvoAnimation(OnvoMotion.control, value: count)
        .frame(minWidth: look == .reply ? 24 : nil, minHeight: look == .page ? 40 : 36, alignment: look == .reply ? .top : .center)
        .padding(.horizontal, 10)
        .touchHeight(from: look == .page ? 40 : 36)
        .padding(.horizontal, -10)
    }
}

struct LikeButton: View {
    let post: Message
    private var commands = PostCommands()
    /// The finger is still down after a long press, and lifting it must not like the post.
    @State private var wasHeld = false
    private let look: PostActionLook

    init(post: Message, look: PostActionLook = .card) {
        self.post = post
        self.look = look
    }

    var body: some View {
        let isOn = commands.isOn(.like, post), count = commands.count(.like, post)
        PostActionButton(icon: .heart, label: tr("post.like"), count: count, tint: OnvoColor.heart, isOn: isOn, look: look) {
            if wasHeld { wasHeld = false } else { commands.toggle(.like, post) }
        }
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
            guard count > 0 else { return }
            wasHeld = true
            Haptics.play(.thud)
            commands.showReactions(post)
        })
        .onChange(of: isOn) { wasHeld = false }
        // A press that ends outside the button leaves the flag behind.
        .task(id: wasHeld) {
            guard wasHeld else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { wasHeld = false }
        }
    }
}

struct SaveButton: View {
    let post: Message
    private let look: PostActionLook
    private var commands = PostCommands()

    init(post: Message, look: PostActionLook = .card) {
        self.post = post
        self.look = look
    }

    var body: some View {
        PostActionButton(icon: .bookmark, label: tr("post.bookmark"), tint: OnvoColor.save, isOn: commands.isOn(.save, post), look: look) {
            commands.toggle(.save, post)
        }
    }
}

private struct RepostButton: View {
    let post: Message
    private let look: PostActionLook
    private var commands = PostCommands()

    init(post: Message, look: PostActionLook = .card) {
        self.post = post
        self.look = look
    }

    var body: some View {
        let isOn = commands.isOn(.repost, post), count = commands.count(.repost, post)
        Menu {
            Button { commands.toggle(.repost, post) } label: {
                Label(tr(isOn ? "feed.a11y.undoRepost" : "post.repost"), onvo: .repost)
            }
            Button { commands.quote(post) } label: { Label(tr("postMenu.quote"), onvo: .quote) }
        } label: {
            PostActionLabel(icon: .repost, count: count, tint: OnvoColor.repost, isOn: isOn, look: look)
        }
        .accessibilityLabel(tr("post.repost"))
        .accessibilityValue(count > 0 ? OnvoFormat.grouped(count) : "")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
