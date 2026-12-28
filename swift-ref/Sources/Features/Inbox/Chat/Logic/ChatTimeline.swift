import Foundation

/// One row of a chat: a message with its place in the conversation.
struct ChatLine: Identifiable, Equatable, Sendable {
    enum Delivery: Equatable, Sendable {
        case sending, waiting, failed(OutboxMessage.Failure), sent, read
    }

    let id: String
    let message: ChatMessage
    /// The message in the outbox while it has no copy on the server.
    var entry: String?
    let isMine: Bool
    /// The first and the last message of a run by one person.
    var startsRun = true
    var endsRun = true
    var heading: ChatTimeline.Heading?
    var delivery: Delivery?

    var showsTime: Bool { !message.removed && (endsRun || message.editedAt != nil) }

    func renamed(_ id: String, delivery: Delivery?) -> ChatLine {
        ChatLine(id: id, message: message, entry: entry, isMine: isMine, startsRun: startsRun, endsRun: endsRun, heading: heading, delivery: delivery)
    }

    /// Accepted messages can be answered, also one that exists only here.
    var isSettled: Bool {
        switch delivery {
        case .sending, .waiting, .failed: false
        case .sent, .read, nil: true
        }
    }
}

/// Runs, day headings and delivery marks.
enum ChatTimeline {
    enum Heading: Equatable, Sendable { case today, yesterday, weekday(Date), date(Date) }

    static let pause: TimeInterval = 5 * 60

    /// - Parameters:
    ///   - messages: from the server, oldest first.
    ///   - entries: of the outbox, in the order they were written.
    ///   - viewer: who reads. In a direct chat everything that is not from the other person is
    ///     the viewer's, so it works before the account is known.
    static func lines(_ messages: [ChatMessage], entries: [OutboxEntry] = [], identities: [String: String] = [:],
                      chat: ChatID, viewer: String?, members: [ChatMention] = [],
                      now: Date = Date(), calendar: Calendar = .current) -> [ChatLine] {
        var lines = messages.map { message in
            let isMine = if case .direct(let peer) = chat { message.senderId != peer } else { message.senderId == viewer }
            return ChatLine(id: identities[message.id] ?? "m" + message.id, message: message, isMine: isMine)
        }
        add(entries, to: &lines, identities: identities, viewer: viewer ?? "", members: members)
        group(&lines, now: now, calendar: calendar)
        if case .direct = chat, let last = lines.indices.last, lines[last].isMine, !lines[last].message.removed,
           lines[last].delivery == nil {
            lines[last].delivery = lines[last].message.isSeen ? .read : .sent
        }
        return lines
    }

    private static func add(_ entries: [OutboxEntry], to lines: inout [ChatLine], identities: [String: String],
                            viewer: String, members: [ChatMention]) {
        let ids = Set(lines.map(\.message.id))
        var claimed: Set<String> = []
        for entry in entries {
            if let server = entry.serverID, !entry.isOnlyHere, ids.contains(server) { continue }
            // The answer to an attempt got lost, but the message is already there.
            if entry.serverID == nil, entry.message.attempts > 0,
               let index = lines.firstIndex(where: {
                   $0.isMine && $0.entry == nil && identities[$0.message.id] == nil
                       && !claimed.contains($0.message.id) && entry.matches($0.message)
               }) {
                claimed.insert(lines[index].message.id)
                continue
            }
            // The clock of this phone may be behind the server's.
            let written = entry.message.createdAt
            var place = lines.endIndex
            if entry.isOnlyHere, let next = lines.firstIndex(where: { $0.message.createdAt > written }) { place = next }
            let date = max(written, place > 0 ? lines[place - 1].message.createdAt : written)
            var message = entry.shown(as: viewer, date: date)
            message.mentions = message.body.map { ChatText.tagged(in: $0, members: members) } ?? []
            // Reactions and edits need the ID of the server. A message that is only here has its own way.
            let accepted = entry.isOnlyHere ? nil : entry.serverID
            lines.insert(ChatLine(id: entry.id, message: accepted.map(message.renamed) ?? message,
                                  entry: accepted == nil ? entry.id : nil, isMine: true, delivery: delivery(of: entry)),
                         at: place)
        }
    }

    /// Accepted messages have no mark of their own. Only the newest one of a chat gets one.
    private static func delivery(of entry: OutboxEntry) -> ChatLine.Delivery? {
        switch entry.message.state {
        case .sending: .sending
        case .waiting: .waiting
        case .failed(let failure): .failed(failure)
        case .sent: nil
        }
    }

    private static func group(_ lines: inout [ChatLine], now: Date, calendar: Calendar) {
        for index in lines.indices {
            let message = lines[index].message, date = message.createdAt
            guard index > 0 else {
                lines[index].heading = heading(date, now: now, calendar: calendar)
                continue
            }
            let previous = lines[index - 1]
            let gap = date.timeIntervalSince(previous.message.createdAt)
            let isSameDay = calendar.isDate(previous.message.createdAt, inSameDayAs: date)
            lines[index].heading = isSameDay ? nil : heading(date, now: now, calendar: calendar)
            let continues = isSameDay && previous.message.senderId == message.senderId && previous.isMine == lines[index].isMine
                && gap >= 0 && gap < pause && !previous.message.removed && !message.removed
                && message.reply == nil && !message.isStoryReply
            lines[index].startsRun = !continues
            lines[index - 1].endsRun = !continues
        }
    }

    static func heading(_ date: Date, now: Date, calendar: Calendar) -> Heading {
        if calendar.isDate(date, inSameDayAs: now) { return .today }
        if let day = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: day) { return .yesterday }
        return calendar.component(.year, from: date) == calendar.component(.year, from: now) ? .weekday(date) : .date(date)
    }
}

extension ChatMessage {
    func renamed(_ id: String) -> ChatMessage {
        ChatMessage(id: id, senderId: senderId, recipientId: recipientId, body: body, mediaType: mediaType, game: game,
                    hasOtherAttachment: hasOtherAttachment, storyLabel: storyLabel, reply: reply, mentions: mentions,
                    reactions: reactions, editedAt: editedAt, removed: removed, isSeen: isSeen, readAt: readAt,
                    createdAt: createdAt, author: author, tag: tag)
    }

    /// What is left of an unsent message.
    mutating func unsend() {
        body = ""
        game = nil
        reply = nil
        mentions = []
        reactions = []
        editedAt = nil
        removed = true
    }
}
