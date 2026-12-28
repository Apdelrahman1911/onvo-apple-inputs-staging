import Foundation
import Observation
import OnvoPlay

/// The room's chat. Messages live only as long as the room, on every device.
///
/// There are no threads: the room, the own group and every other player are separate
/// conversations inside one log.
@MainActor @Observable
final class RoomChatModel {
    struct Entry: Identifiable, Equatable {
        /// Stays the same when the room confirms an own message.
        let id: String
        fileprivate(set) var message: RoomChatMessage
        let sentAt: Date
        let isMine: Bool
        /// Kept with the message, because the sender may leave.
        let senderName: String
        /// Where it is shown. A private message belongs to the other player in both directions.
        let conversation: RoomChatTarget
        /// Sent, but the room has not returned it yet.
        fileprivate(set) var isPending = false
        /// Holds the message of the room itself. The room's copy and its receipt come in any order.
        fileprivate var isConfirmed = true
        /// The message it answers, as it was when the answer came.
        var quote: ChatQuote?
        /// The one emoji of each seat.
        fileprivate(set) var votes: [String: String] = [:]

        /// The same thing as in every other chat, so that one row can show them all.
        func shown(me: String?) -> ChatMessage {
            let emojis = votes.isEmpty ? [] : Dictionary(grouping: votes.keys) { votes[$0]! }
                .map { ChatReaction(emoji: $0.key, count: $0.value.count, mine: me.map($0.value.contains) ?? false) }
                .sorted { ($0.count, $1.emoji) > ($1.count, $0.emoji) }
            return ChatMessage(id: message.id, senderId: message.from, recipientId: nil, body: message.text, mediaType: nil, game: nil,
                               hasOtherAttachment: false, storyLabel: nil, reply: quote, mentions: [], reactions: emojis, editedAt: nil,
                               removed: false, isSeen: false, readAt: nil, createdAt: sentAt, author: nil)
        }
    }

    /// What the message field can do right now.
    enum Availability: Equatable { case ready, muted, reconnecting, readOnly, off }

    /// Counted like the service counts, where one emoji can take several units.
    static let maxLength = 300
    private static let maxEntries = 100
    private static let maxFloating = 3
    /// The room refuses a second message within half a second.
    private static let sendInterval: TimeInterval = 0.5

    private(set) var entries: [Entry] = []
    private(set) var unreadTargets: Set<RoomChatTarget> = []
    private(set) var unread = 0
    /// Newest messages of others for the lines over the game. Never private ones: others may see the screen.
    private(set) var floating: [Entry] = []
    /// In order: the room, the own group, then every player who can be written to.
    private(set) var conversations: [RoomChatTarget] = []
    private(set) var availability: Availability = .off
    /// Players whose messages this player does not want to see. Forgotten with the room.
    private(set) var hiddenSeats: Set<String> = []
    /// Players whose account this player blocked. They can not be shown again from the chat.
    private(set) var blockedSeats: Set<String> = []

    /// Where the next message goes.
    var target: RoomChatTarget = .room {
        didSet {
            guard target != oldValue else { return }
            draft = ""
            answering = nil
            markSeen()
        }
    }
    /// The unsent message. It survives closing the sheet, but never moves to other readers:
    /// words for one person must not end up in the room.
    var draft = ""
    /// The message that the next one answers.
    var answering: ChatQuote?
    /// Replies and reactions reach the others. Older room services do not pass them on.
    private(set) var takesReactions = false
    /// The chat is on screen, so new messages count as read.
    var isVisible = false {
        didSet {
            guard isVisible else { return }
            floating.removeAll()
            markSeen()
        }
    }

    // A block can arrive after a public or team message. Keep other senders' badges intact.
    @ObservationIgnored private var unreadCounts: [RoomChatTarget: [String: Int]] = [:]
    @ObservationIgnored private var boundary: Boundary?
    @ObservationIgnored private var nextSendAt = Date.distantPast
    @ObservationIgnored private var nextLocalID = 0
    @ObservationIgnored private let deliver: (String, RoomChatTarget, String?) async throws -> Void
    @ObservationIgnored private let deliverReaction: (String?, String, RoomChatTarget) async throws -> Void
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let sleep: (Duration) async throws -> Void

    /// - Parameter send: delivers a message and throws the room's refusal.
    ///   The last word is the message it answers.
    /// - Parameter react: delivers an emoji for a message, or takes it back.
    init(send: @escaping (String, RoomChatTarget, String?) async throws -> Void,
         react: @escaping (String?, String, RoomChatTarget) async throws -> Void = { _, _, _ in },
         now: @escaping () -> Date = { Date() },
         sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        deliver = send
        deliverReaction = react
        self.now = now
        self.sleep = sleep
    }

    /// The messages of one conversation, without hidden players.
    func messages(in conversation: RoomChatTarget) -> [Entry] {
        entries.filter { $0.conversation == conversation && !isHidden($0) }
    }

    // MARK: Receiving

    func receive(_ message: RoomChatMessage, mine: Bool, senderName: String) {
        let conversation = Self.conversation(of: message, mine: mine)
        guard conversations.contains(conversation) else { return }
        if mine, confirm(message, in: conversation) { return }
        let entry = Entry(id: message.id, message: message, sentAt: now(), isMine: mine,
                          senderName: senderName, conversation: conversation, quote: message.reply.flatMap { quote(of: $0, in: conversation) })
        append(entry)
        guard !mine, !isHidden(entry), !(isVisible && target == conversation) else { return }
        unreadCounts[conversation, default: [:]][message.from, default: 0] += 1
        publishUnread()
        if case .direct = conversation { return }
        floating = Array((floating + [entry]).suffix(Self.maxFloating))
    }

    /// Somebody else's, or the own one from the room.
    func receive(_ reaction: RoomChatReaction, mine: Bool) {
        let conversation: RoomChatTarget = if case .direct = reaction.target, !mine { .direct(reaction.from) } else { reaction.target }
        // An ID alone could name a message that its sender can not see.
        guard let index = entries.firstIndex(where: { $0.message.id == reaction.message && $0.conversation == conversation }) else { return }
        entries[index].votes[reaction.from] = reaction.emoji
    }

    private func quote(of id: String, in conversation: RoomChatTarget) -> ChatQuote? {
        entries.first { $0.message.id == id && $0.conversation == conversation }.map(quote(of:))
    }

    func quote(of entry: Entry) -> ChatQuote {
        ChatQuote(id: entry.message.id, senderId: entry.message.from, author: entry.senderName.isEmpty ? nil : entry.senderName,
                  body: entry.message.text, title: nil)
    }

    func dismissFloating(_ id: Entry.ID) {
        floating.removeAll { $0.id == id }
    }

    /// Lines nobody could see are old news once the game is in view again.
    func clearFloating() { floating.removeAll() }

    private static func conversation(of message: RoomChatMessage, mine: Bool) -> RoomChatTarget {
        if case .direct = message.target, !mine { return .direct(message.from) }
        return message.target
    }

    /// The room returns every message to its sender. The waiting copy becomes the real one.
    private func confirm(_ message: RoomChatMessage, in conversation: RoomChatTarget) -> Bool {
        guard let index = entries.firstIndex(where: {
            !$0.isConfirmed && $0.conversation == conversation && $0.message.text == message.text
        }) else { return false }
        entries[index].message = message
        entries[index].isPending = false
        entries[index].isConfirmed = true
        return true
    }

    private func append(_ entry: Entry) {
        entries.append(entry)
        if entries.count > Self.maxEntries { entries.removeFirst(entries.count - Self.maxEntries) }
    }

    // MARK: Sending

    /// Shows the message at once and removes it again when the room refuses it.
    func send(_ text: String) async throws {
        let text = Self.clipped(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !text.isEmpty, availability == .ready, let me = boundary?.me else { return }
        let conversation = target
        let room = boundary
        let answered = answering
        answering = nil
        nextLocalID += 1
        let id = "local-\(nextLocalID)"
        append(Entry(id: id, message: RoomChatMessage(id: id, from: me, text: text, target: conversation),
                     sentAt: now(), isMine: true, senderName: "", conversation: conversation, isPending: true, isConfirmed: false,
                     quote: answered))
        do {
            try await waitForTurn()
            // The room or the group changed while this one waited.
            guard boundary == room else { throw PlayError.sessionChanged }
            try await deliver(text, conversation, takesReactions ? answered?.id : nil)
            settle(id)
        } catch {
            entries.removeAll { $0.id == id && !$0.isConfirmed }
            if target == conversation, answering == nil { answering = answered }
            throw error
        }
    }

    /// Shows the emoji at once. The same one again takes it back, and so does a refusal.
    func react(_ emoji: String, to id: Entry.ID) async {
        guard takesReactions, availability == .ready, let me = boundary?.me, let index = entries.firstIndex(where: { $0.id == id }),
              entries[index].isConfirmed else { return }
        let message = entries[index].message.id, conversation = entries[index].conversation
        let before = entries[index].votes[me], next = before == emoji ? nil : emoji
        entries[index].votes[me] = next
        do {
            try await deliverReaction(next, message, conversation)
        } catch {
            guard let index = entries.firstIndex(where: { $0.id == id }), entries[index].votes[me] == next else { return }
            entries[index].votes[me] = before
        }
    }

    /// The messages of the open conversation as rows of a chat, with runs and days.
    func lines(calendar: Calendar = .current) -> [ChatLine] {
        let shown = messages(in: target), me = boundary?.me
        var lines = ChatTimeline.lines(shown.map { $0.shown(me: me) }, chat: .group("room"), viewer: me, now: now(), calendar: calendar)
        for index in lines.indices {
            let entry = shown[index]
            // The row must stay the same when the room confirms an own message.
            lines[index] = lines[index].renamed(entry.id, delivery: entry.isPending ? .sending : nil)
            // A chat of minutes needs no day above it, only one at midnight.
            if index == 0 { lines[index].heading = nil }
        }
        return lines
    }

    static func length(of text: String) -> Int { text.utf16.count }

    /// As much as fits, without cutting a character in half.
    static func clipped(_ text: String) -> String {
        var text = text
        while length(of: text) > maxLength { text.removeLast() }
        return text
    }

    /// Two quick messages both arrive: the second waits instead of being refused.
    private func waitForTurn() async throws {
        let start = max(now(), nextSendAt)
        nextSendAt = start.addingTimeInterval(Self.sendInterval)
        let delay = start.timeIntervalSince(now())
        if delay > 0 { try await sleep(.milliseconds(Int((delay * 1000).rounded(.up)))) }
    }

    private func settle(_ id: Entry.ID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].isPending = false
    }

    // MARK: Following the room

    /// Follows what this seat may do now, for example after a group change.
    func update(room: RoomSnapshot?) {
        guard let room else { return reset() }
        let audience = Boundary(room)
        if audience != boundary {
            // Nobody may read on in a group they left, so a new audience starts empty.
            reset()
            boundary = audience
        }
        // The game's world changes many times a second. Only real differences may reach the screen.
        let next = Self.conversations(in: room).filter { !isBlocked($0) }
        if next != conversations { conversations = next }
        if !conversations.contains(target) { target = conversations.first ?? .room }
        for gone in unreadCounts.keys where !conversations.contains(gone) { unreadCounts[gone] = nil }
        publishUnread()
        if takesReactions != room.takesReactions { takesReactions = room.takesReactions }
        let state = Self.availability(in: room, hasConversation: !conversations.isEmpty)
        if state != availability { availability = state }
    }

    func reset() {
        entries.removeAll()
        floating.removeAll()
        unreadCounts.removeAll()
        publishUnread()
        conversations.removeAll()
        hiddenSeats.removeAll()
        target = .room
        draft = ""
        answering = nil
        availability = .off
        boundary = nil
    }

    static func conversations(in room: RoomSnapshot) -> [RoomChatTarget] {
        let audience = room.audience
        var result: [RoomChatTarget] = []
        if audience.roomChat { result.append(.room) }
        if audience.groupChat { result.append(.group) }
        if audience.direct {
            result += room.members
                .filter { $0.connected && !$0.spectator && $0.id != room.selfID }
                .map { .direct($0.id) }
        }
        return result
    }

    private static func availability(in room: RoomSnapshot, hasConversation: Bool) -> Availability {
        if hasConversation, room.audience.canChat, room.status == .connected { return .ready }
        if room.me?.textMuted == true { return .muted }
        if room.status == .reconnecting { return .reconnecting }
        return hasConversation ? .readOnly : .off
    }

    // MARK: Hiding a player

    func setHidden(_ hidden: Bool, seat: String) {
        if hidden { hiddenSeats.insert(seat) } else { hiddenSeats.remove(seat) }
        guard hidden else { return }
        floating.removeAll { $0.message.from == seat }
        clearUnread(from: [seat])
    }

    /// The accounts behind the seats arrive after the first messages, so this also cleans up.
    func setBlocked(_ seats: Set<String>, in room: RoomSnapshot?) {
        guard seats != blockedSeats else { return }
        blockedSeats = seats
        floating.removeAll { seats.contains($0.message.from) }
        clearUnread(from: seats)
        if let room { update(room: room) }
    }

    private func isBlocked(_ conversation: RoomChatTarget) -> Bool {
        if case .direct(let seat) = conversation { blockedSeats.contains(seat) } else { false }
    }

    func isHidden(_ entry: Entry) -> Bool {
        !entry.isMine && (hiddenSeats.contains(entry.message.from) || blockedSeats.contains(entry.message.from))
    }

    // MARK: Unread

    private func clearUnread(from seats: Set<String>) {
        guard !seats.isEmpty else { return }
        for target in unreadCounts.keys {
            for seat in seats { unreadCounts[target]?[seat] = nil }
            if unreadCounts[target]?.isEmpty == true { unreadCounts[target] = nil }
        }
        publishUnread()
    }

    private func markSeen() {
        guard isVisible, unreadCounts[target] != nil else { return }
        unreadCounts[target] = nil
        publishUnread()
    }

    private func publishUnread() {
        let targets = Set(unreadCounts.keys)
        if targets != unreadTargets { unreadTargets = targets }
        let count = unreadCounts.values.reduce(0) { $0 + $1.values.reduce(0, +) }
        if count != unread { unread = count }
    }

    /// Everything that decides who can read along.
    private struct Boundary: Equatable {
        let room: String
        let me: String
        let scope: String?
        let roomChat: Bool
        let groupChat: Bool
        let direct: Bool

        init(_ room: RoomSnapshot) {
            self.room = room.id
            me = room.selfID
            scope = room.audience.scope
            roomChat = room.audience.roomChat
            groupChat = room.audience.groupChat
            direct = room.audience.direct
        }
    }
}
