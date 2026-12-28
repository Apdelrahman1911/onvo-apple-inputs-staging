import SwiftUI
import UIKit

struct StoryCommentRow: View {
    let comment: StoryComment
    let isStoryOwner: Bool
    let canReport: Bool
    /// Nil below an answer and when the story has ended.
    let reply: (() -> Void)?
    let like: () -> Void
    let report: () -> Void

    private var isGuest: Bool { comment.isAnonymous || comment.author.isGuest }

    var body: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            face
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    MemberName(isGuest ? Author.guest.name : comment.author.name, badges: isGuest ? [] : comment.author.badgeMarks,
                               style: .label, weight: .semibold)
                        .foregroundStyle(OnvoColor.text)
                    if let date = RelativeTime.date(from: comment.createdAt) {
                        Text(verbatim: OnvoFormat.relative(date))
                            .onvoFont(.caption)
                            .foregroundStyle(OnvoColor.textTertiary)
                            .fixedSize()
                    }
                }
                Text(verbatim: comment.body)
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.text)
                    .autoDirection(comment.body)
                    .fixedSize(horizontal: false, vertical: true)
                if let reply {
                    Button(action: reply) {
                        Text(tr("stories.reply")).onvoLabelFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.textSecondary).touchHeight(from: 28)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(tr("stories.comments.a11y.replyTo", ["name": comment.author.name]))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            likes
        }
        .padding(.vertical, OnvoSpacing.sm)
        .contentShape(Rectangle())
        .contextMenu {
            if let reply { Button(action: reply) { Label(tr("stories.reply"), onvo: .comment) } }
            Button { UIPasteboard.general.string = comment.body } label: { Label(tr("stories.comments.copy"), onvo: .copy) }
            // Nobody knows who a guest is, so there is no account to report.
            if canReport, !isGuest {
                DangerButton(tr("stories.comments.reportUser", ["username": comment.author.username]), onvo: .flag, action: report)
            }
        }
    }

    @ViewBuilder
    private var face: some View {
        if isGuest {
            GuestAvatar(author: comment.author, size: 36)
        } else {
            NavigationLink(value: Route.profile(comment.author)) {
                Avatar(url: comment.author.avatarUrl, name: comment.author.name, size: 36)
                    .overlay { if isStoryOwner { AvatarShape(comment.author.avatarUrl).strokeBorder(OnvoColor.ring, lineWidth: 2) } }
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(comment.author.name)
        }
    }

    private var likes: some View {
        VStack(spacing: -6) {
            IconButton(.heart, label: tr(comment.liked ? "stories.like.undo" : "stories.like"), isOn: comment.liked,
                       tint: OnvoColor.heart, size: 32, action: like)
            if comment.likes > 0 {
                Text(verbatim: OnvoFormat.compact(comment.likes))
                    .onvoFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.textSecondary)
                    .accessibilityLabel(tr("stories.like.a11y.count", ["count": comment.likes]))
            }
        }
    }
}

/// A comment on its way, or one that did not arrive.
struct PendingCommentRow: View {
    let comment: PendingComment
    let isClosed: Bool
    let retry: () -> Void
    let discard: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            if comment.isAnonymous {
                GuestAvatar(size: 36)
            } else {
                Avatar(url: app.status?.user.avatarUrl, name: name, size: 36)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).onvoFont(.label).foregroundStyle(OnvoColor.text)
                Text(verbatim: comment.body)
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.text)
                    .autoDirection(comment.body)
                    .fixedSize(horizontal: false, vertical: true)
                if comment.hasFailed { failure } else {
                    Text(tr("stories.comments.sending")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, OnvoSpacing.sm)
        .opacity(comment.hasFailed ? 1 : 0.6)
    }

    private var name: String {
        comment.isAnonymous ? Author.guest.name : app.status?.user.displayName ?? app.status?.user.username ?? ""
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: 0) {
            Hint(tr("stories.comments.notSent"), icon: .alert, tone: .danger)
            HStack(spacing: OnvoSpacing.lg) {
                if !isClosed { action(tr("stories.viewer.retry"), OnvoColor.accent, retry) }
                action(tr("stories.comments.discard"), OnvoColor.textSecondary, discard)
            }
        }
    }

    private func action(_ title: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).onvoLabelFont(.meta, weight: .semibold).foregroundStyle(color).touchHeight(from: 32) }
            .buttonStyle(.pressable)
    }
}
