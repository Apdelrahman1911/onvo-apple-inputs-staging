import SwiftUI

/// What the pages of a group do to it, with the words for what went wrong.
@MainActor
struct GroupActions: DynamicProperty {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(ChatOutbox.self) private var outbox

    static func warning(_ leaving: InboxModel.Leaving) -> String {
        switch leaving {
        case .member: tr("inbox.group.leaveText")
        case .owner: tr("inbox.group.leaveOwner")
        case .last: tr("inbox.group.leaveLast")
        }
    }

    /// Leaves for good: back to the list, and nothing of the group stays on this device.
    func leave(_ chat: ChatModel) async {
        guard case .group(let id) = chat.chat, let viewer = chat.viewer else { return }
        Haptics.play(.warning)
        do {
            try await model.api.groups.removeMember(viewer, from: id)
        } catch {
            if APIError.shown(error) != nil { model.toasts.error(tr("toast.networkError")) }
            return
        }
        router.leave(chat.chat)
        outbox.clear(chat.chat)
        for list in [model.inbox.groups, model.inbox.groupGames] {
            list.items.filter { $0.groupId == id }.forEach { list.remove(id: $0.id) }
        }
        // The server now says that the group is gone, which deletes the saved copy.
        _ = try? await model.api.groups.thread(id)
    }

    func remove(_ person: Author, from chat: ChatModel) async {
        guard case .group(let id) = chat.chat else { return }
        do {
            try await model.api.groups.removeMember(person.id, from: id)
            await chat.refresh()
        } catch {
            if APIError.shown(error) != nil { model.toasts.error(tr("toast.networkError")) }
        }
    }
}
