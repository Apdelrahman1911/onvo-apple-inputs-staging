import SwiftUI

/// One comment, or one reply below a comment.
struct GameCommentRow: View {
    let comment: GameComment
    /// The username of the game's maker.
    let creator: String
    /// The reader's own stars. They change on this page before the comments know it.
    let ownVote: Int?
    let isReply: Bool
    let isMember: Bool
    let isThreadOpen: Bool
    let actions: Actions

    struct Actions {
        var like: (GameComment) -> Void = { _ in }
        var reply: (GameComment) -> Void = { _ in }
        var toggleThread: (GameComment) -> Void = { _ in }
        var delete: (GameComment) -> Void = { _ in }
        var report: (GameComment) -> Void = { _ in }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            NavigationLink(value: Route.profile(username: comment.username)) {
                Avatar(url: comment.avatarUrl, name: comment.displayName ?? comment.username, size: isReply ? 28 : 36)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(comment.name)
            VStack(alignment: .leading, spacing: 4) {
                heading
                ExpandableText(text: comment.body, lines: 8, color: OnvoColor.text)
                buttons
            }
        }
        .contentShape(Rectangle())
        .contextMenu { menu }
    }

    // MARK: Heading

    private var heading: some View {
        FlowLayout(spacing: 6, lineSpacing: 2) {
            MemberName(comment.displayName ?? "\u{2066}@\(comment.username)\u{2069}", badges: comment.marks.badgeMarks, style: .label)
                .foregroundStyle(OnvoColor.text)
            if comment.username == creator {
                Text(tr("games.replies.creator"))
                    .onvoLabelFont(.caption, weight: .semibold)
                    .foregroundStyle(OnvoColor.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(OnvoColor.accentSoft, in: Capsule())
            } else if let stars = comment.mine ? ownVote : comment.stars {
                HStack(spacing: 2) {
                    Icon(.star, filled: true, size: 13).foregroundStyle(OnvoColor.star)
                    Text(verbatim: "\(stars)").onvoLabelFont(.caption, weight: .semibold).foregroundStyle(OnvoColor.text)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("games.replies.stars", ["n": stars]))
            }
            if let date = comment.createdAt {
                Text(verbatim: time(date))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textTertiary)
                    .accessibilityLabel(OnvoFormat.spoken(date))
            }
        }
    }


    private func time(_ date: Date) -> String {
        Date().timeIntervalSince(date) < 60 ? tr("games.replies.now") : OnvoFormat.relative(date)
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack(alignment: .center, spacing: OnvoSpacing.lg) {
            FlowLayout(spacing: OnvoSpacing.lg, lineSpacing: 0) {
                like
                if isMember, !isReply {
                    textButton(tr("games.replies.reply")) { actions.reply(comment) }
                }
                if !isReply, comment.replyCount > 0 {
                    textButton(isThreadOpen ? tr("games.replies.hide") : tr("games.replies.view", count: comment.replyCount)) {
                        actions.toggleThread(comment)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Menu { menu } label: {
                Icon(.more, size: 18)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.textTertiary)
                    .frame(width: OnvoSize.touch, height: 34)
                    .touchHeight(from: 34)
            }
            .accessibilityLabel(tr("share.more"))
            .padding(.trailing, -OnvoSpacing.md)
        }
    }

    @ViewBuilder
    private var like: some View {
        if isMember {
            Button { actions.like(comment) } label: { heart.frame(minHeight: 34).touchHeight(from: 34) }
                .buttonStyle(PressableButtonStyle(scale: 0.9))
                .accessibilityLabel(tr("games.replies.like"))
                .accessibilityValue(comment.likes > 0 ? "\(comment.likes)" : "")
                .accessibilityAddTraits(comment.liked ? .isSelected : [])
        } else if comment.likes > 0 {
            heart.frame(minHeight: 34).accessibilityElement(children: .combine).accessibilityLabel(tr("games.replies.like"))
                .accessibilityValue("\(comment.likes)")
        }
    }

    private var heart: some View {
        HStack(spacing: 5) {
            Icon(.heart, filled: comment.liked, size: 18)
                .foregroundStyle(comment.liked ? OnvoColor.heart : OnvoColor.textSecondary)
                .scaleEffect(comment.liked ? 1.06 : 1)
            if comment.likes > 0 {
                Text(verbatim: OnvoFormat.compact(comment.likes))
                    .onvoLabelFont(.meta)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(comment.likes)))
                    .foregroundStyle(OnvoColor.textSecondary)
            }
        }
        .onvoAnimation(OnvoMotion.pop, value: comment.liked)
    }

    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .onvoLabelFont(.meta, weight: .semibold)
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(minHeight: 34)
                .touchHeight(from: 34)
        }
        .buttonStyle(.pressable)
    }

    // MARK: Menu

    @ViewBuilder
    private var menu: some View {
        Button { UIPasteboard.general.string = comment.body } label: { Label(tr("games.replies.copy"), onvo: .copy) }
        if comment.mine {
            DangerButton(tr("games.replies.delete"), onvo: .trash) { actions.delete(comment) }
        } else {
            Button { actions.report(comment) } label: { Label(tr("games.report.reply"), onvo: .flag) }
        }
    }
}
