import SwiftUI

/// What a row, a folder and the page of a question can do, with the words for each result.
///
///     private var actions = InboxActions()
@MainActor
struct InboxActions: DynamicProperty {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(ChatOutbox.self) private var outbox

    var inbox: InboxModel { model.inbox }

    // MARK: Opening

    /// - Parameter isShare: opens the chat at the shared game instead of its end.
    func open(_ entry: InboxEntry, isShare: Bool = false) {
        switch entry.content {
        case .direct(let chat) where isShare: outbox.open(chat.chat, at: chat.lastMessage.id)
        case .group(let chat) where isShare: if let message = chat.lastMessage { outbox.open(chat.chat, at: message.id) }
        default: break
        }
        switch entry.content {
        case .direct(let chat): router.show(.direct(ChatPeer(chat.peer)))
        case .group(let chat): router.show(.group(id: chat.groupId))
        case .question(let question), .sent(let question): router.show(.question(messageId: question.id))
        }
    }

    // MARK: Chats

    func setMuted(_ muted: Bool, _ entry: InboxEntry) {
        attempt {
            switch entry.content {
            case .direct(let chat): try await inbox.setMuted(muted, chat)
            case .group(let chat): try await inbox.setMuted(muted, chat)
            default: break
            }
        }
    }

    func markRead(_ entry: InboxEntry) {
        attempt {
            switch entry.content {
            case .direct(let chat): try await inbox.markRead(chat)
            case .group(let chat): try await inbox.markRead(chat)
            default: break
            }
        }
    }

    func leave(_ group: GroupChat) {
        attempt {
            try await inbox.leave(group)
            // Nothing of the group stays on this device: no draft, no waiting message, and the
            // refusal of this request deletes the saved copy.
            outbox.clear(group.chat)
            _ = try? await inbox.api.groups.thread(group.groupId)
        }
    }

    func delete(_ chat: DirectChat) {
        attempt {
            try await inbox.delete(chat)
            // Nothing of it stays on this device: no draft, no waiting message, and the empty
            // answer takes the place of the saved copy.
            outbox.clear(chat.chat)
            _ = try? await inbox.api.direct.thread(chat.peer.id)
        }
    }

    // MARK: Questions

    func setArchived(_ archived: Bool, _ question: Message) {
        attempt {
            try await inbox.setArchived(archived, question)
            guard archived else { return }
            toasts.success(tr("inbox.question.archived"), action: Toast.Action(title: tr("inbox.question.undo")) {
                attempt { try await inbox.setArchived(false, question) }
            })
        }
    }

    func delete(_ question: Message) {
        attempt { try await inbox.delete(question) }
    }

    /// Blocks an anonymous sender without revealing who they are.
    func setBlocked(_ blocked: Bool, senderOf question: Message) {
        attempt {
            try await inbox.setBlocked(blocked, senderOf: question)
            toasts.success(tr(blocked ? "questions.sender.blocked" : "inbox.unmuted"))
        }
    }

    func unsend(_ question: Message) {
        attempt {
            try await inbox.unsend(question)
            toasts.success(tr("sent.unsent"))
        }
    }

    func report(_ question: Message) { router.present(.report(ReportTarget(kind: .message, id: question.id))) }

    func openPlans() { router.present(.membership(MembershipFocus(plan: .plus, topic: .messages))) }

    /// Changes show at once. By the time one is refused, its row is back.
    private func attempt(_ change: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await change()
            } catch {
                guard let error = APIError.shown(error) else { return }
                // Without a connection that is what to say. Everything else would only puzzle.
                if error.httpStatus == 0 { toasts.failure(error) } else { toasts.error(tr("settings.account.actionError")) }
            }
        }
    }
}

extension ChatPeer {
    init(_ author: Author) { self.init(handle: author.username.isEmpty ? author.id : author.username, author: author) }
}

/// The questions the inbox asks before something that can not be taken back.
enum InboxConfirmation {
    case delete(Message)
    case unsend(Message)
    case leave(GroupChat, InboxModel.Leaving)
    case deleteChat(DirectChat)
}

extension View {
    /// - Parameter then: runs when the person agreed, before the server answered.
    func confirms(_ pending: Binding<InboxConfirmation?>, then: @escaping () -> Void = {}) -> some View {
        modifier(InboxConfirming(pending: pending, then: then))
    }
}

private struct InboxConfirming: ViewModifier {
    @Binding var pending: InboxConfirmation?
    let then: () -> Void
    private var actions = InboxActions()

    init(pending: Binding<InboxConfirmation?>, then: @escaping () -> Void) {
        _pending = pending
        self.then = then
    }

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: isAsking, presenting: pending) { pending in
                Button(button(pending), role: .destructive) { perform(pending) }
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: { Text(message($0)) }
    }

    private var isAsking: Binding<Bool> { Binding { pending != nil } set: { if !$0 { pending = nil } } }

    private var title: String {
        switch pending {
        case .delete: tr("confirm.deleteQuestionTitle")
        case .unsend: tr("sent.unsendTitle")
        case .leave: tr("inbox.group.leave")
        case .deleteChat: tr("inbox.row.deleteTitle")
        case nil: ""
        }
    }

    private func button(_ pending: InboxConfirmation) -> String {
        switch pending {
        case .delete: tr("confirm.delete")
        case .unsend: tr("sent.unsend")
        case .leave: tr("inbox.group.leave")
        case .deleteChat: tr("confirm.delete")
        }
    }

    private func message(_ pending: InboxConfirmation) -> String {
        switch pending {
        case .delete: tr("confirm.deleteQuestionBody")
        case .unsend: tr("sent.unsendBody")
        case .leave(_, .member): tr("inbox.group.leaveText")
        case .leave(_, .owner): tr("inbox.group.leaveOwner")
        case .leave(_, .last): tr("inbox.group.leaveLast")
        case .deleteChat(let chat): tr("inbox.row.deleteText", ["name": chat.peer.name])
        }
    }

    private func perform(_ pending: InboxConfirmation) {
        Haptics.play(.warning)
        then()
        switch pending {
        case .delete(let question): actions.delete(question)
        case .unsend(let question): actions.unsend(question)
        case .leave(let group, _): actions.leave(group)
        case .deleteChat(let chat): actions.delete(chat)
        }
    }
}
