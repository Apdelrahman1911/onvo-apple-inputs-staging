import SwiftUI

/// A row with everything that can be done to it: a tap, swipes, and the menu under a long press.
struct InboxRowButton: View {
    let entry: InboxEntry
    var isShare = false
    let onConfirm: (InboxConfirmation) -> Void
    let onBlock: (Author) -> Void
    @Environment(AppRouter.self) private var router
    @Environment(AppModel.self) private var model
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var direction
    private var actions = InboxActions()

    init(entry: InboxEntry, isShare: Bool = false, onConfirm: @escaping (InboxConfirmation) -> Void,
         onBlock: @escaping (Author) -> Void) {
        self.entry = entry
        self.isShare = isShare
        self.onConfirm = onConfirm
        self.onBlock = onBlock
    }

    var body: some View {
        if let chat = entry.chat {
            row.contextMenu { menu } preview: {
                // The preview is drawn outside of the app's views and gets nothing from them.
                ChatPeek(entry: entry, chat: chat, api: model.api, viewer: model.status?.user.id)
                    .environment(\.locale, locale)
                    .environment(\.layoutDirection, direction)
            }
        } else {
            row.contextMenu { menu }
        }
    }

    private var row: some View {
        Button { actions.open(entry, isShare: isShare) } label: { InboxRow(entry: entry, isShare: isShare) }
            .buttonStyle(.row)
            .background(isOpen ? OnvoColor.fill : .clear)
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            .swipeActions(edge: .leading, allowsFullSwipe: true) { if !isShare { leading } }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) { if !isShare { trailing } }
    }

    /// Beside the list right now.
    private var isOpen: Bool {
        guard router.splits(.inbox), let page = router.stacks[.inbox]!.detail.first else { return false }
        switch (entry.content, page) {
        // A link knows the name, a push only the ID.
        case (.direct(let chat), .direct(let peer)): return [chat.peer.username, chat.peer.id].contains(peer.handle)
        case (.group(let chat), .group(let id)), (.group(let chat), .groupInfo(let id)): return chat.groupId == id
        case (.question(let question), .question(let id)), (.sent(let question), .question(let id)): return question.id == id
        default: return false
        }
    }

    // MARK: Swipes

    @ViewBuilder
    private var leading: some View {
        if entry.unread > 0 {
            Button { actions.markRead(entry) } label: { Label(tr("inbox.row.markRead"), onvo: .checkDouble) }
                .tint(SwipeTone.read)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch entry.content {
        // The first one stands at the edge, where a long swipe ends. All of them ask first.
        case .direct(let chat):
            Button { onConfirm(.deleteChat(chat)) } label: { Label(tr("inbox.row.delete"), onvo: .trash) }
                .tint(SwipeTone.danger)
            muteButton.tint(SwipeTone.quiet)
        case .group(let chat):
            LeaveButton(group: chat, isSwipe: true, onConfirm: onConfirm).tint(SwipeTone.danger)
            muteButton.tint(SwipeTone.quiet)
        case .question(let question):
            archiveButton(question).tint(SwipeTone.quiet)
            // Not marked as destructive: the list would take the row away before the question.
            Button { onConfirm(.delete(question)) } label: { Label(tr("inbox.delete"), onvo: .trash) }
                .tint(SwipeTone.danger)
        case .sent(let question):
            if question.sentStatus?.answered != true { unsendButton(question).tint(SwipeTone.danger) }
        }
    }

    // MARK: Menu

    @ViewBuilder
    private var menu: some View {
        switch entry.content {
        case .direct(let chat):
            if !isShare { chatItems }
            Button { router.open(.profile(chat.peer)) } label: { Label(tr("shell.viewProfile"), onvo: .person) }
            Divider()
            if !isShare {
                DangerButton(tr("inbox.row.delete"), onvo: .trash) { onConfirm(.deleteChat(chat)) }
            }
            DangerButton(tr("postMenu.block", ["username": chat.peer.username]), onvo: .ban) { onBlock(chat.peer) }
        case .group(let chat):
            if !isShare { chatItems }
            Button { router.open(.groupInfo(id: chat.groupId)) } label: { Label(tr("inbox.group.members"), onvo: .people) }
            if !isShare {
                Divider()
                LeaveButton(group: chat, onConfirm: onConfirm)
            }
        case .question(let question):
            archiveButton(question)
            QuestionSenderItems(question: question, onBlock: onBlock)
            Button { actions.report(question) } label: { Label(tr("inbox.report"), onvo: .flag) }
            Divider()
            DangerButton(tr("inbox.delete"), onvo: .trash) { onConfirm(.delete(question)) }
        case .sent(let question):
            if let post = question.postId, question.sentStatus?.answered == true {
                Button { router.open(.thread(postId: post, messageId: nil)) } label: { Label(tr("sent.viewAnswer"), onvo: .reply) }
            } else {
                unsendButton(question)
            }
        }
    }

    @ViewBuilder
    private var chatItems: some View {
        muteButton
        if entry.unread > 0 {
            Button { actions.markRead(entry) } label: { Label(tr("inbox.row.markRead"), onvo: .checkDouble) }
        }
    }

    private var muteButton: some View {
        Button { actions.setMuted(!entry.isMuted, entry) } label: {
            Label(tr(entry.isMuted ? "inbox.row.unmute" : "inbox.row.mute"), onvo: entry.isMuted ? .bell : .bellOff)
        }
    }

    private func archiveButton(_ question: Message) -> some View {
        let isArchived = model.inbox.isArchived(question)
        return Button { actions.setArchived(!isArchived, question) } label: {
            Label(tr(isArchived ? "inbox.unarchive" : "inbox.archive"), onvo: isArchived ? .unarchive : .archive)
        }
    }

    /// Taking a question back belongs to ONVO Plus.
    private func unsendButton(_ question: Message) -> some View {
        Button {
            if model.seesHints { onConfirm(.unsend(question)) } else { actions.openPlans() }
        } label: {
            Label(tr("sent.unsend"), onvo: model.seesHints ? .undo : .lock)
        }
    }
}

private enum SwipeTone {
    /// The system writes white on a swipe action, so all of them have to carry it.
    static let read = Color(hex: 0x4F6E00)
    static let quiet = Color(hex: 0x5C6356)
    static let danger = OnvoColor.dangerFill
}

/// Asks the server who owns the group, because the words of the question depend on it.
private struct LeaveButton: View {
    let group: GroupChat
    /// A role would take the row away before the question, and the color would be the system's.
    var isSwipe = false
    let onConfirm: (InboxConfirmation) -> Void
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        Button(role: isSwipe ? nil : .destructive) {
            Task {
                do { onConfirm(.leave(group, try await model.inbox.leaving(group))) } catch { toasts.failure(error) }
            }
        } label: {
            Label(tr("inbox.group.leave"), onvo: .signOut)
        }
        .tint(isSwipe ? OnvoColor.dangerFill : .red)
    }
}

/// Blocking whoever asked. Nothing for old questions that can not be traced to anybody.
struct QuestionSenderItems: View {
    let question: Message
    let onBlock: (Author) -> Void
    @Environment(AppModel.self) private var model
    private var actions = InboxActions()
    private var people = PeopleActions()

    init(question: Message, onBlock: @escaping (Author) -> Void) {
        self.question = question
        self.onBlock = onBlock
    }

    var body: some View {
        if model.inbox.canBlock(senderOf: question) {
            let isBlocked = model.inbox.isBlocked(senderOf: question)
            Button { actions.setBlocked(!isBlocked, senderOf: question) } label: {
                Label(tr(isBlocked ? "profile.unblock" : "profile.block"), onvo: isBlocked ? .undo : .ban)
            }
        } else if let author = question.author, !question.isAnonymous, !author.isGuest {
            if people.isBlocked(author) {
                Button { Task { await people.setBlocked(false, author) } } label: { Label(tr("profile.unblock"), onvo: .undo) }
            } else {
                Button { onBlock(author) } label: { Label(tr("postMenu.block", ["username": author.username]), onvo: .ban) }
            }
        }
    }
}
