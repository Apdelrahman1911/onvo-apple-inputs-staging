import SwiftUI

/// The entries behind the three dots, a long press and the VoiceOver actions of a post.
struct PostMenuItems: View {
    let post: Message
    var threadOwner: Author?
    /// Nil opens the thread with the keyboard up.
    var onReply: (() -> Void)?
    private var commands = PostCommands()

    init(post: Message, threadOwner: Author? = nil, onReply: (() -> Void)? = nil) {
        self.post = post
        self.threadOwner = threadOwner
        self.onReply = onReply
    }

    var body: some View {
        let may = commands.permissions(post, threadOwner: threadOwner)
        Section {
            entry("postMenu.addReply", .reply) { if let onReply { onReply() } else { commands.reply(post) } }
            if may.canQuote { entry("postMenu.quote", .quote) { commands.quote(post) } }
            if may.canShare { entry("post.share", .share) { commands.share(post) } }
            if may.canCopyLink { entry("postMenu.copyLink", .link) { commands.copyLink(post, threadOwner: threadOwner) } }
            if may.canCopyText { entry("feed.menu.copyText", .copy) { commands.copyText(post) } }
            if may.canSeeReactions { entry("postMenu.viewInteractions", .people) { commands.showReactions(post) } }
        }
        Section {
            if may.canEdit { entry(post.isComment ? "feed.menu.editReply" : "postMenu.edit", .pencil) { commands.edit(post) } }
            if may.canHide { entry("postMenu.hide", .eyeOff) { commands.hide(post) } }
            if may.canReport { entry(post.isComment ? "feed.menu.reportReply" : "postMenu.report", .flag) { commands.report(post) } }
            if may.canBlock, let author = post.author {
                DangerButton(tr("postMenu.block", ["username": author.username]), onvo: .ban) { commands.block(author) }
            }
            if may.canDelete {
                DangerButton(tr(post.isComment ? "feed.menu.deleteReply" : "postMenu.delete"), onvo: .trash) { commands.askToDelete(post) }
            }
        }
    }

    private func entry(_ title: String, _ icon: OnvoIcon, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(tr(title), onvo: icon) }
    }
}

/// The three dots at the end of a name line.
struct PostMenuButton: View {
    let post: Message
    var threadOwner: Author?
    var onReply: (() -> Void)?

    var body: some View {
        Menu {
            PostMenuItems(post: post, threadOwner: threadOwner, onReply: onReply)
        } label: {
            Icon(.more, size: 18)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(tr("post.menu"))
        // The dots end exactly above the bookmark, and the touch area does not push the line apart.
        .padding(.horizontal, -13)
        .padding(.vertical, -13)
    }
}
