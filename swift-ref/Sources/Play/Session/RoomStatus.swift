import Foundation
import Observation
import OnvoPlay

/// The room around the game: its latest state, how the last one ended, and the short
/// messages about both. Wording and moments are those of the browser player.
@MainActor @Observable
final class RoomStatus {
    private(set) var room: RoomSnapshot?
    /// How the last room ended without the player's wish, to offer the way back.
    private(set) var ending: RoomEnding?
    private(set) var hostReturn: HostReturn?

    @ObservationIgnored var notify: (PlayNotice) -> Void = { _ in }
    @ObservationIgnored var onRequest: (RoomJoinRequest) -> Void = { _ in }
    /// The people list is on screen, so a new request needs no message.
    @ObservationIgnored var isRoomVisible: () -> Bool = { false }
    @ObservationIgnored private let time: PlayTime
    @ObservationIgnored private var hostTimer: Task<Void, Never>?
    @ObservationIgnored private var expiryTimer: Task<Void, Never>?
    @ObservationIgnored private var endingTimer: Task<Void, Never>?

    init(time: PlayTime = .live) {
        self.time = time
    }

    func enter(_ room: RoomSnapshot, created: Bool) {
        clearEnding()
        self.room = room
        showHostAway(room)
        warnBeforeExpiry(room.policy)
        if !created { notify(PlayNotice(text: tr("player.toast.joined", ["room": room.name]), tone: .good)) }
    }

    /// The room goes on with another game. Until it is there, nothing can be asked of it.
    func startMove() {
        room?.status = .reconnecting
        endHostReturn()
    }

    /// The same room in its next game. Nobody came or went, so there is nothing to tell.
    func finishMove(in new: RoomSnapshot) {
        room = new
        showHostAway(new)
        warnBeforeExpiry(new.policy)
    }

    /// - Returns: false when only the game's own world moved, which happens many times a second.
    func update(_ new: RoomSnapshot) -> Bool {
        guard let old = room, !new.looksLike(old) else { return false }
        room = new
        if new.hostReturnAt != old.hostReturnAt {
            if new.hostReturnAt == nil { notify(PlayNotice(text: tr("player.host.back"))) }
            showHostAway(new)
        }
        if new.policy != old.policy { warnBeforeExpiry(new.policy) }
        if new.status != old.status {
            let isBack = new.status == .connected
            notify(PlayNotice(text: tr(isBack ? "player.presence.connected" : "player.presence.reconnecting"),
                              tone: isBack ? .good : .info))
        } else if new.members.count != old.members.count {
            notify(PlayNotice(text: tr(new.members.count > old.members.count ? "player.toast.playerJoined" : "player.toast.playerLeft")))
        }
        let known = Set(old.requests.map(\.id))
        let requests = new.requests.filter { !known.contains($0.id) }
        requests.last.map(onRequest)
        if !requests.isEmpty, !isRoomVisible() {
            Haptics.play(.tap)
            notify(PlayNotice(text: tr("player.room.newRequest"), icon: .personPlus))
        }
        return true
    }

    func leave(reason: String?) {
        let last = room
        room = nil
        endHostReturn()
        expiryTimer?.cancel()
        guard let reason, let last else { return }
        let ending = RoomEnding(roomID: last.id, name: last.name, wasMine: last.isHost, reason: reason)
        self.ending = ending
        // Without a way back it is only a message. A room that is over stays until the player answers.
        guard !ending.isOver, !PlayerWords.canRejoin(after: reason) else { return }
        endingTimer = after(.seconds(6)) { $0.ending = nil }
    }

    func clearEnding() {
        endingTimer?.cancel()
        ending = nil
    }

    /// The player left their own room and still holds the seat for a moment.
    func holdOwnRoom(_ listing: RoomListing) {
        guard room == nil, listing.holdsOwnSeat, let until = listing.hostReturnAt else { return }
        show(HostReturn(roomID: listing.id, deadline: PlayTime.date(until), isMine: true))
    }

    func stop() {
        room = nil
        clearEnding()
        endHostReturn()
        expiryTimer?.cancel()
    }

    // MARK: Deadlines

    private func showHostAway(_ room: RoomSnapshot) {
        guard let until = room.hostReturnAt else { return endHostReturn() }
        show(HostReturn(roomID: room.id, deadline: PlayTime.date(until), isMine: false))
    }

    private func show(_ value: HostReturn) {
        hostTimer?.cancel()
        let left = value.deadline.timeIntervalSince(time.now())
        guard left > 0 else { return hostReturn = nil }
        hostReturn = value
        hostTimer = after(.seconds(left)) { $0.hostReturn = nil }
    }

    private func endHostReturn() {
        hostTimer?.cancel()
        hostReturn = nil
    }

    private func warnBeforeExpiry(_ policy: RoomPolicy?) {
        expiryTimer?.cancel()
        guard let policy, let end = policy.expiresAt.map(PlayTime.date) else { return }
        let left = end.timeIntervalSince(time.now())
        guard left > 0 else { return }
        expiryTimer = after(.seconds(max(0, left - policy.warningSeconds))) { status in
            Haptics.play(.warning)
            let clock = end.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Self.locale))
            status.notify(PlayNotice(text: tr("player.toast.endsSoon", ["time": clock]), icon: .timer))
        }
    }

    /// Times follow the app's language, with Latin digits in both.
    private static var locale: Locale {
        Locale(identifier: L.shared.locale.rawValue + "@numbers=latn")
    }

    private func after(_ delay: Duration, _ action: @escaping @MainActor (RoomStatus) -> Void) -> Task<Void, Never> {
        Task { [weak self, time] in
            guard (try? await time.sleep(delay)) != nil, !Task.isCancelled, let self else { return }
            action(self)
        }
    }
}

extension RoomSnapshot {
    /// Equal in everything the app shows. The game's world is the page's business.
    func looksLike(_ other: RoomSnapshot) -> Bool {
        var same = other
        same.state = state
        same.version = version
        return same == self
    }
}
