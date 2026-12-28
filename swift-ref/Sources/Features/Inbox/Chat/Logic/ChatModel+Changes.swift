import Foundation

/// What the viewer does in a chat.
extension ChatModel {
    // MARK: Changes

    enum Change { case react(String?), edit(String), unsend }

    /// Shows the change at once and takes it back when the server refuses it.
    /// - Returns: whether it was accepted.
    @discardableResult
    func change(_ line: ChatLine, _ change: Change) async -> Bool {
        if let entry = line.entry {
            changeHere(entry, line, change)
            return true
        }
        let id = line.message.id
        guard pending[id] == nil else { return false }
        var message = line.message
        let emoji: String?
        switch change {
        case .react(let choice):
            emoji = choice == message.myReaction ? nil : choice
            message.react(choice)
        case .edit(let text):
            emoji = nil
            message.body = text
            message.editedAt = Date()
            message.mentions = ChatText.tagged(in: text, members: others.map { ChatMention(id: $0.id, username: $0.username) })
        case .unsend:
            emoji = nil
            message.unsend()
        }
        pending[id] = message
        show()
        var isAccepted = false
        do {
            switch chat {
            case .direct(let peer): try await Self.perform(change, emoji: emoji, on: id, in: peer, api.direct)
            case .group(let group): try await Self.perform(change, emoji: emoji, on: id, in: group, api.groups)
            }
            isAccepted = true
            if islandMessage?.id == id { islandMessage = message }
            history.update(id) { $0 = message }
            // A copy that is still in the outbox gives way to the server's.
            if !history.messages.contains(where: { $0.id == id }) { await refresh() } else { readSoon() }
        } catch {
            if APIError.shown(error) != nil { notice = .actionFailed }
        }
        pending[id] = nil
        show()
        return isAccepted
    }

    private static func perform(_ change: Change, emoji: String?, on id: String, in chat: String, _ api: some ChatRoutes) async throws {
        switch change {
        case .react: try await api.react(emoji, to: id, in: chat)
        case .edit(let text): try await api.edit(id, body: text, in: chat)
        case .unsend: try await api.unsend(id, in: chat)
        }
    }

    /// A message without a copy on the server behaves like all others.
    private func changeHere(_ entry: String, _ line: ChatLine, _ change: Change) {
        guard line.isSettled else { return }
        outbox.change(entry) { entry in
            switch change {
            case .react(let emoji): entry.reaction = emoji == entry.reaction ? nil : emoji
            case .edit(let text):
                let old = entry.message
                entry.message = OutboxMessage(to: old.chat, body: text, game: old.game?.card, reply: old.reply,
                                              id: UUID(uuidString: old.id) ?? UUID(), createdAt: old.createdAt)
                entry.message.state = .sent
                entry.editedAt = Date()
            case .unsend: entry.isRemoved = true
            }
        }
        show()
    }

    // MARK: Sending

    func send(_ draft: ChatDraft) {
        let message = OutboxMessage(to: chat, body: draft.text, game: draft.game?.card, reply: draft.reply)
        outbox.enqueue(message, after: history.messages.last?.createdAt)
        show()
    }

    // MARK: The chat itself

    func setMuted(_ muted: Bool) async {
        let before = isMuted
        isMuted = muted
        do {
            switch chat {
            case .direct(let id): try await api.direct.setMuted(muted, chat: id)
            case .group(let id): try await api.groups.setMuted(muted, chat: id)
            }
        } catch {
            isMuted = before
            if APIError.shown(error) != nil { notice = .networkError }
        }
    }

    /// The new look is there at once, for everybody in the chat.
    /// - Returns: false when it stays as it was.
    func setTheme(_ theme: ChatSkin?) async -> Bool {
        let before = self.theme
        self.theme = theme
        do {
            switch chat {
            case .direct(let id): try await api.direct.setTheme(theme, chat: id)
            case .group(let id): try await api.groups.setTheme(theme, chat: id)
            }
            return true
        } catch {
            self.theme = before
            if APIError.shown(error) != nil { notice = .networkError }
            return false
        }
    }

    /// The person was blocked or unblocked, here or on another screen.
    func blockChanged(_ blocked: Bool) async {
        guard isBlocked != blocked else { return }
        isBlocked = blocked
        updateLock()
        show()
        await refresh()
    }
}

extension ChatLine {
    func holding(_ message: ChatMessage) -> ChatLine {
        ChatLine(id: id, message: message, entry: entry, isMine: isMine, startsRun: startsRun, endsRun: endsRun,
                 heading: heading, delivery: message.removed ? nil : delivery)
    }

    /// Only the newest message of a chat shows whether it was read.
    var unmarked: ChatLine {
        var line = self
        line.delivery = nil
        return line
    }
}
