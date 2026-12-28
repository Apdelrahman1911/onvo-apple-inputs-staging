import Foundation
import Observation
import OnvoPlay

/// State of the interface around one running game that is not part of the game or its room.
@MainActor @Observable
final class PlayerUI {
    let session: PlaySession
    private(set) var entry: RoomEntryModel
    let control: RoomControlModel

    /// The controls are one round button.
    var isCollapsed: Bool
    var corner: PlayerCorner {
        didSet { defaults.set(corner.rawValue, forKey: Self.cornerKey) }
    }
    /// The controls went quiet because nobody touched them for a while.
    private(set) var isFaded = false
    /// The sheet stands beside the game: on iPad and in landscape.
    var usesSidePanel = false
    /// Messages of others float over the game for a moment.
    var showsFloatingChat: Bool {
        didSet { defaults.set(showsFloatingChat, forKey: Self.floatingKey) }
    }
    var isAskingToClose = false
    /// The offer to go back into a lost room, once it was put away.
    var dismissedEnding: RoomEnding?
    /// The keyboard needs the room, so the sheet grows while writing.
    var isWriting = false
    /// Where a page inside the sheet leads back to. Nil when the game itself opened it.
    private(set) var back: PlayerPanel?

    private static let cornerKey = "player.corner"
    private static let floatingKey = "player.floatingChat"
    private static let backgroundVoiceKey = "player.knowsBackgroundVoice"
    private static let fadeDelay = Duration.seconds(4)
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var fade: Task<Void, Never>?
    @ObservationIgnored private var hasHintedOrientation = false

    init(session: PlaySession, defaults: UserDefaults = .standard) {
        self.session = session
        self.defaults = defaults
        entry = RoomEntryModel(session: session)
        control = RoomControlModel(session: session)
        isCollapsed = session.game.player.layout == .minimal
        corner = defaults.string(forKey: Self.cornerKey).flatMap(PlayerCorner.init) ?? .topLeft
        showsFloatingChat = defaults.object(forKey: Self.floatingKey) as? Bool ?? true
    }

    var game: Game { session.game }
    var room: RoomSnapshot? { session.room }
    var title: String { PlayerText.title(of: session.game) }
    /// Whether this game has rooms at all.
    var isOnline: Bool { session.isOnline }

    /// Alone or in a room without voice, the microphone explains what voice needs.
    var offersPlus: Bool {
        PlusOffer.applies(room: room, isOnline: isOnline, hasInvite: entry.invite != nil)
    }

    /// A joiner's own plan can explain the difference, but only the room controls voice.
    var joinerVoiceKey: String {
        guard session.hasAccount else { return "player.plus.ownerRequired" }
        let badge = session.me?.membershipBadge
        if badge == "creator" { return "player.plus.ownerRequiredCreator" }
        if badge == "plus" || entry.benefits?.voiceIncluded == true { return "player.plus.ownerRequiredMember" }
        return "player.plus.ownerRequired"
    }

    /// The host of this room, when Plus as a gift would let them turn on voice. Only whoever made the room
    /// counts, and a hidden host stays hidden.
    var giftedHost: Author? {
        guard session.hasAccount, let room, !room.isHost, room.hasCreatorHost == true, offersPlus else { return nil }
        return session.people[room.hostID]?.author
    }

    var micState: MicState { MicState(room: room, mic: session.voice.mic, offersPlus: offersPlus) }

    /// The second picture shows more of the game than the cover the player just tapped.
    var backdrop: String? { game.images.dropFirst().first ?? game.cover }

    /// The line about public rooms. Nil for games without rooms, when nobody knows and when there are none.
    var activity: String? {
        guard isOnline else { return nil }
        return RoomActivity(list: entry.loadedRooms, playing: game.playersOnline, rooms: game.publicRooms)
            .flatMap { $0.rooms > 0 ? PlayerText.activity($0) : nil }
    }

    /// The player entered or left a room. What belonged to the last one goes.
    func roomChanged() {
        control.reset()
        if room != nil { entry.forgetInvite() }
    }

    /// The room went on with another game. What was made for the old one goes with it.
    func gameChanged() {
        control.reset()
        entry = RoomEntryModel(session: session)
        isCollapsed = game.player.layout == .minimal
        hasHintedOrientation = false
    }

    /// Once, for games that were made for the other way of holding the phone.
    func hintOrientation(isLandscape: Bool) {
        guard !hasHintedOrientation, session.panel == nil else { return }
        hasHintedOrientation = true
        switch game.player.orientation {
        case .portrait where isLandscape: hint("player.toast.portrait")
        case .landscape where !isLandscape: hint("player.toast.landscape")
        default: break
        }
    }

    private func hint(_ key: String) { session.notice = PlayNotice(text: tr(key), icon: .rotatePhone) }

    /// Once on this device: nobody expects a game to be heard after leaving the app.
    func voiceConnected() {
        guard session.panel == nil, !defaults.bool(forKey: Self.backgroundVoiceKey) else { return }
        defaults.set(true, forKey: Self.backgroundVoiceKey)
        session.notice = PlayNotice(text: tr("player.voice.inBackground"), icon: .headphones)
    }

    // MARK: Panels

    func toggle(_ panel: PlayerPanel) {
        session.panel = session.panel == panel ? nil : panel
    }

    func panelChanged(from old: PlayerPanel?, to new: PlayerPanel?) {
        back = PanelTrail.back(from: old, to: new, current: back)
        control.clearError()
        if new == nil { wakeControls() }
    }

    /// A guest, or somebody hidden in this room. No page they open may tell who is looking.
    var isUnseen: Bool { !session.hasAccount || room?.me?.anonymous == true }

    /// Whether this player can write to the account behind a seat, and not only to the seat.
    func canWrite(to seat: String) -> Bool {
        !isUnseen && seat != room?.selfID && session.people[seat] != nil && !session.chat.blockedSeats.contains(seat)
    }

    /// To the page before, or to the game when there was none.
    func goBack() { session.panel = back }

    /// The way to invite, on top of the open room. The way back is known before the page changes, so that the room stays where it is.
    func inviteFromRoom() {
        back = session.panel
        session.panel = .invite
    }

    /// Alone, people come first; in a room the invitation can go out at once.
    func invite() {
        session.panel = room == nil ? .room : .invite
    }

    func tapMic() {
        switch micState {
        case .plus: session.panel = .plus
        case .off, .opening, .live: session.voice.toggleMic()
        case .hidden, .listenOnly: break
        }
    }

    /// Alone there is nothing to lose. In a room the player may only want to put it away.
    func close(_ play: PlayCenter) {
        if room == nil { play.close() } else { isAskingToClose = true }
    }

    // MARK: Fading

    /// A touch on the controls brings them back and starts the wait again.
    func wakeControls() {
        isFaded = false
        fade?.cancel()
        fade = Task { [weak self] in
            try? await Task.sleep(for: Self.fadeDelay)
            guard !Task.isCancelled else { return }
            self?.isFaded = true
        }
    }

    func stop() { fade?.cancel() }
}
