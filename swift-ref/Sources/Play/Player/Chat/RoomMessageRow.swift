import SwiftUI
import UIKit
import OnvoPlay

/// A message of the room, in the row that all chats of ONVO share. What is special here: a seat can belong to a guest, a
/// profile opens inside the player, and the menu knows the seat.
struct RoomMessageRow: View {
    let ui: PlayerUI
    let line: ChatLine
    let scene: ChatScene
    let isHighlighted: Bool
    @Binding var report: PlayerReport?
    @Binding var blocking: Author?
    let onQuote: (ChatQuote) -> Void

    private var session: PlaySession { ui.session }
    private var seat: String { line.message.senderId }
    private var person: RoomPerson? { session.people[seat] }
    /// Kept with the message, because the sender may leave.
    private var name: String { session.chat.entries.first { $0.id == line.id }?.senderName ?? "" }

    var body: some View {
        MessageRow(line: line, scene: scene, author: line.isMine ? nil : person?.author, isHighlighted: isHighlighted,
                   perform: perform, onQuote: onQuote, guestName: line.isMine ? nil : name,
                   onPerson: { _ in session.panel = .profile(seat: seat) }) {
            SeatFace(seat: ui.room?.member(seat), person: person, name: name, size: ChatLayout.face)
        } more: {
            items
        }
    }

    private func perform(_ action: MessageAction) {
        switch action {
        case .react(let emoji): Task { await session.chat.react(emoji, to: line.id) }
        case .reply:
            guard let entry = session.chat.entries.first(where: { $0.id == line.id }) else { return }
            Haptics.play(.select)
            session.chat.answering = session.chat.quote(of: entry)
        case .copy:
            UIPasteboard.general.string = line.message.body
            Haptics.play(.success)
        default: break
        }
    }

    @ViewBuilder
    private var items: some View {
        if person != nil {
            Button { session.panel = .profile(seat: seat) } label: { Label(tr("player.member.viewProfile"), onvo: .person) }
        }
        if ui.canWrite(to: seat) {
            Button { session.panel = .message(seat: seat) } label: { Label(tr("player.profile.message"), onvo: .chat) }
        } else if session.chat.conversations.contains(.direct(seat)), session.chat.target != .direct(seat) {
            Button { session.chat.target = .direct(seat) } label: { Label(tr("player.member.message"), onvo: .chat) }
        }
        Button { session.chat.setHidden(true, seat: seat) } label: { Label(tr("player.chat.hidePlayer"), onvo: .eyeOff) }
        Divider()
        if let person {
            DangerButton(tr("player.profile.report"), onvo: .flag) { report = .player(id: person.id) }
            if session.hasAccount {
                DangerButton(tr("postMenu.block", ["username": person.username]), onvo: .ban) { blocking = person.author }
            }
        } else if let room = session.room, room.listing.listed, !session.game.isLink {
            // Nobody knows the account of a guest. The room they write in can be looked at.
            DangerButton(tr("player.room.report"), onvo: .flag) { report = .room(id: room.id, game: session.game.id) }
        }
    }
}
