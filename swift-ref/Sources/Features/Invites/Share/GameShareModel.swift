import Foundation
import Observation

/// What the share sheet is about to send, and how it goes out.
@MainActor @Observable
final class GameShareModel {
    let game: Game
    let room: GameShareRoom?
    var wantsInvite = true
    /// Nil until the person changes it, so that the text can follow what is shared.
    private var written: String?
    private(set) var isPublishing = false

    init(game: Game, room: GameShareRoom?) {
        self.game = game
        self.room = room
    }

    func plan(_ facts: SharePlan.RoomFacts?) -> SharePlan {
        SharePlan(game: game.id, isMultiplayer: game.isMultiplayer, room: facts, wantsInvite: wantsInvite)
    }

    /// What the field shows: the own text, or the one that fits what is shared.
    subscript(message key: String?) -> String {
        get { written ?? key.map { tr($0) } ?? "" }
        set { written = newValue }
    }

    /// The room as this device sits in it, or as the public list has it.
    func facts(live: Room?, isMine: Bool, listed: LoadState<[Room]>?) -> SharePlan.RoomFacts? {
        guard let room else { return nil }
        let known = live ?? listed?.value?.first { $0.id == room.id }
        guard let known else {
            // A complete list without it means private, or over. Its address works for both.
            return SharePlan.RoomFacts(id: room.id, isListed: listed?.value == nil ? nil : false)
        }
        return SharePlan.RoomFacts(
            id: room.id, isListed: known.listed, isLocked: known.locked, isFull: known.isFull, requiresCode: known.requiresCode,
            allowsGuests: known.allowGuests && game.allowsGuests, isMine: isMine
        )
    }

    /// Posts and stories only take public rooms. The player shows why it did not work.
    func publish(_ session: PlaySession?) async {
        guard let session, !isPublishing else { return }
        isPublishing = true
        defer { isPublishing = false }
        if (try? await session.perform(.listed(true))) != nil { Haptics.play(.success) }
    }
}
