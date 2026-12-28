import Foundation

/// Everything here shows at once and is taken back when the server refuses. The error goes on
/// to the caller, who has the words for it.
extension InboxModel {
    // MARK: Chats

    func setMuted(_ muted: Bool, _ chat: DirectChat) async throws {
        var row = chat
        row.muted = muted
        try await direct.replace(row) { [api] in try await api.direct.setMuted(muted, chat: chat.peer.id) }
    }

    func setMuted(_ muted: Bool, _ chat: GroupChat) async throws {
        var row = chat
        row.muted = muted
        try await groups.replace(row) { [api] in try await api.groups.setMuted(muted, chat: chat.groupId) }
    }

    /// The other person sees that it was read, so this only follows a deliberate tap.
    func markRead(_ chat: DirectChat) async throws {
        var row = chat
        row.unread = 0
        try await direct.replace(row) { [api] in try await api.direct.markRead(chat.peer.id, through: chat.lastMessage.id) }
    }

    func markRead(_ chat: GroupChat) async throws {
        guard let message = chat.lastMessage else { return }
        var row = chat
        row.unread = 0
        try await groups.replace(row) { [api] in try await api.groups.markRead(chat.groupId, through: message.id) }
    }

    /// An open chat told the server what was read. Its row has no dot when the reader comes back.
    func wasRead(_ chat: ChatID, through message: String) {
        for var row in direct.items where row.chat == chat && row.lastMessage.id == message && row.unread > 0 {
            row.unread = 0
            direct.replace(row)
        }
        for var row in groups.items where row.chat == chat && row.lastMessage?.id == message && row.unread > 0 {
            row.unread = 0
            groups.replace(row)
        }
    }

    enum Leaving: Hashable { case member, owner, last }

    /// What leaving means depends on who owns the group and who is left in it.
    func leaving(_ group: GroupChat) async throws -> Leaving {
        if group.count == 1 { return .last }
        let info = try await api.groups.thread(group.groupId, limit: 1).group
        guard info.ownerId == me else { return .member }
        return info.members.contains { $0.id != me } ? .owner : .last
    }

    func leave(_ group: GroupChat) async throws {
        guard let me else { throw APIError(httpStatus: 0, rawCode: "network_error", message: "") }
        rowsMove()
        try await groups.remove(id: group.id) { [api] in try await api.groups.removeMember(me, from: group.groupId) }
        // The same group can be in the list with an older message.
        groups.items.filter { $0.groupId == group.groupId }.forEach { groups.remove(id: $0.id) }
        groupGames.items.filter { $0.groupId == group.groupId }.forEach { groupGames.remove(id: $0.id) }
    }

    /// The chat goes from this person's inbox. Whoever is on the other side keeps it.
    func delete(_ chat: DirectChat) async throws {
        rowsMove()
        try await direct.remove(id: chat.id) { [api] in try await api.direct.delete(chat.peer.id) }
        directGames.items.filter { $0.peer.id == chat.peer.id }.forEach { directGames.remove(id: $0.id) }
        forgetFeedback(from: chat.peer.id)
    }

    // MARK: Questions

    /// The question as any list has it.
    func question(_ id: String) -> Message? {
        questions.items.first { $0.id == id } ?? archive.items.first { $0.id == id }
    }

    func sentQuestion(_ id: String) -> Message? { sent.items.first { $0.id == id } }

    func isArchived(_ question: Message) -> Bool {
        if archive.items.contains(where: { $0.id == question.id }) { return true }
        if questions.items.contains(where: { $0.id == question.id }) { return false }
        return question.isArchived
    }

    func setArchived(_ archived: Bool, _ question: Message) async throws {
        let (from, to) = archived ? (questions, archive) : (archive, questions)
        rowsMove()
        try await from.remove(id: question.id) { [api] in
            if archived { try await api.questions.archive([question.id]) } else { try await api.questions.unarchive([question.id]) }
        }
        // A folder that nobody opened yet loads it by itself.
        guard to.health == .ready else { return }
        rowsMove()
        to.insert(question, at: to.items.firstIndex { $0.createdAt < question.createdAt } ?? to.items.count)
    }

    func delete(_ question: Message) async throws {
        let list = isArchived(question) ? archive : questions
        rowsMove()
        try await list.remove(id: question.id) { [api] in try await api.questions.delete([question.id]) }
        forget(question.id)
    }

    /// The question was answered or is gone.
    func forget(_ id: String) {
        questions.remove(id: id)
        archive.remove(id: id)
        Task { [drafts] in await drafts.save("", for: id) }
    }

    /// The person who asked sees this with ONVO Plus. Call it only for a question on screen.
    func markSeen(_ question: Message) async {
        guard isUnread(question) else { return }
        opened.insert(question.id)
        do { try await api.questions.markSeen([question.id]) } catch { opened.remove(question.id) }
    }

    /// Old questions without a name carry no key, so their sender can not be blocked.
    func canBlock(senderOf question: Message) -> Bool { question.isAnonymous && question.senderVuse != nil }

    func isBlocked(senderOf question: Message) -> Bool {
        question.senderVuse.flatMap { blockedSenders[$0] } ?? question.senderMuted
    }

    /// For a sender without a name. A person with one is blocked with `PeopleActions`.
    func setBlocked(_ blocked: Bool, senderOf question: Message) async throws {
        guard let key = question.senderVuse else { return }
        let before = blockedSenders[key]
        blockedSenders[key] = blocked
        do {
            try await api.questions.setBlocked(blocked, sender: .anonymous(vuse: key))
            // Handles belong to a single message. Only the server can tell which
            // other questions have the same sender. Display labels may collide.
            if !questions.items.isEmpty { await questions.refresh() }
            if !archive.items.isEmpty { await archive.refresh() }
            for row in questions.items + archive.items {
                if let handle = row.senderVuse, blockedSenders[handle] == row.senderMuted {
                    blockedSenders[handle] = nil
                }
            }
        } catch {
            blockedSenders[key] = before
            throw error
        }
    }

    /// Takes a question back. A conflict means that it has just been answered.
    func unsend(_ question: Message) async throws {
        rowsMove()
        do {
            try await sent.remove(id: question.id) { [api] in try await api.questions.unsend(messageId: question.id) }
        } catch let error as APIError where error.httpStatus == 409 {
            await sent.refresh()
            throw error
        }
    }
}
