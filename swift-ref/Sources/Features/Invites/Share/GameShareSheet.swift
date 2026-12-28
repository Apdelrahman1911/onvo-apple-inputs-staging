import SwiftUI

/// Sends a game, an invitation or a room to people, or puts it into a post, a story or
/// another app.
struct GameShareSheet: View {
    @State private var model: GameShareModel
    @State private var card: ShareCardModel
    @State private var path: [PictureStop] = []
    @State private var detent = Self.start
    @Environment(AppModel.self) private var app
    @Environment(PlayCenter.self) private var play
    @Environment(RoomBoard.self) private var rooms
    private var leave = ShareExit()

    private static let start = PresentationDetent.fraction(0.8)

    init(game: Game, room: GameShareRoom?) {
        let model = GameShareModel(game: game, room: room)
        _model = State(initialValue: model)
        _card = State(initialValue: ShareCardModel(item: .game(game, plan: model.plan(model.facts(live: nil, isMine: false, listed: nil)), room: room?.name,
                                                              details: GameLine.facts(game))))
    }

    var body: some View {
        let live = liveRoom
        let plan = model.plan(model.facts(live: live, isMine: isMine, listed: rooms.rooms[model.game.id]))
        let item = ShareItem.game(model.game, plan: plan, room: model.room == nil ? nil : live?.name ?? model.room?.name, details: GameLine.facts(model.game))
        ShareStage(title: tr(model.room == nil ? "invite.title.game" : "invite.title.room"), card: card, path: $path) {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SharedGameHeader(game: model.game, roomName: item.kind == .room ? item.title : nil, seats: live ?? listedRoom, kind: plan.kind)
                if plan.offersInvite { kindChoice }
                if let note = plan.note { ShareNote(note: note, code: model.room.flatMap { rooms.code(of: $0.id) }) }
            }
            .padding(.horizontal, OnvoSpacing.page)
            if app.isMember { recipients(plan, live: live) }
            ShareLinkRow(item: item, story: app.isMember && plan.takesCard ? { story(plan) } : nil) {
                if app.isMember, plan.takesCard { ShareTargetButton(title: tr("invite.post"), icon: .compose) { post(plan) } }
            }
            if app.isMember, plan.room?.isListed == false, !plan.isLinkGame { unlisted }
        }
        .presentationDetents([Self.start, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onvoAnimation(OnvoMotion.control, value: plan)
        .onChange(of: item, initial: true) { _, item in card.show(item) }
        .onChange(of: path) { _, path in if !path.isEmpty { detent = .large } }
        .task { await watchRoom() }
        #if DEBUG
        .task { if DemoMode.sheet == .sharePicture { path = [PictureStop(spot: .instagramStory, design: .cinema)] } }
        #endif
        // Rests inside the player, which already knows its own room.
        .whileVisible(every: RoomPace.step) { await watchRoom() }
    }

    // MARK: Room

    private var liveRoom: Room? {
        guard let room = play.session?.room, room.id == model.room?.id else { return nil }
        return Room(room.listing)
    }

    private var listedRoom: Room? { rooms.rooms[model.game.id]?.value?.first { $0.id == model.room?.id } }
    private var isMine: Bool { liveRoom != nil && play.session?.room?.isHost == true }

    /// Seats go while people read. In the own room the player already knows them.
    private func watchRoom() async {
        if model.room != nil, liveRoom == nil { await rooms.refresh(model.game.id) }
    }

    // MARK: Parts

    private var kindChoice: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            SegmentedPills(selection: $model.wantsInvite, choices: [
                Choice(true, tr("invite.as.play"), icon: .personPlus), Choice(false, tr("invite.as.game"), icon: .games),
            ], fullWidth: true, label: tr("invite.as"))
            if model.wantsInvite { Hint(tr("invite.as.play.help")).transition(.opacity) }
        }
    }

    /// Posts and stories only take public rooms.
    private var unlisted: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Hint(tr("invite.unlisted.publish"))
            if isMine, let session = play.session {
                OnvoButton(tr("invite.unlisted.action"), icon: .globe, kind: .secondary, isLoading: model.isPublishing) {
                    Task { await model.publish(session) }
                }
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
    }

    private func recipients(_ plan: SharePlan, live: Room?) -> some View {
        let letter = InviteLetter(plan: plan, card: GameRef(model.game, kind: plan.kind, room: plan.room?.id),
                                  words: $model[message: plan.messageKey])
        let alone = SharePlan(game: model.game.id, isMultiplayer: model.game.isMultiplayer, wantsInvite: false)
        let plain = InviteLetter(plan: alone, card: GameRef(model.game, kind: .game), words: $model[message: alone.messageKey])
        return RecipientStrip(title: tr(plan.kind == .game ? "share.sendOnOnvo" : "invite.onOnvo"), game: model.game, letter: letter, plain: plain,
                              inside: inside(live)) { failure in
            if failure == .roomClosed { Task { await rooms.refresh(model.game.id) } }
        }
    }

    /// Those who came already. The player knows everybody in its own room, private or not.
    private func inside(_ live: Room?) -> [String] {
        guard let room = model.room?.id else { return [] }
        if live != nil, let session = play.session { return session.people.values.map(\.username) }
        return rooms.faces[room]?.map(\.username) ?? []
    }

    // MARK: On ONVO

    private func post(_ plan: SharePlan) {
        let draft = ComposeDraft(game: model.game, room: model.room, kind: plan.kind)
        leave { $0.present(.compose(draft)) }
    }

    private func story(_ plan: SharePlan) {
        let draft = StoryDraft(game: model.game, room: model.room, kind: plan.kind)
        leave { $0.present(.composeStory(draft)) }
    }
}

/// What is being shared, on its own art.
private struct SharedGameHeader: View {
    let game: Game
    let roomName: String?
    let seats: Room?
    let kind: GameShareKind

    var body: some View {
        GameBanner(game, name: roomName ?? PlayerText.title(of: game), note: detail) {
            FactPill(status.icon, status.text, surface: .onArt)
            Spacer(minLength: 0)
            if let seats { FactPill(.people, RoomWords.seats(seats), surface: .onArt) }
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        roomName == nil ? OnvoFormat.leftToRight("@\(game.creator)") : PlayerText.title(of: game)
    }

    private var status: (text: String, icon: OnvoIcon) {
        switch kind {
        case .game: (tr("invite.as.game"), .games)
        case .invite: (tr("invite.as.play"), .personPlus)
        case .room: (tr("invite.as.room"), .people)
        }
    }
}

private struct ShareNote: View {
    let note: SharePlan.Note
    /// Only known to the device that opened the room. It never goes into a link or a message.
    let code: String?
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        switch note {
        case .locked: InfoNote(tr("invite.locked"), icon: .lock, tone: .warning)
        case .full: InfoNote(tr("invite.full"), icon: .people, tone: .warning)
        case .unlisted: InfoNote(tr("invite.unlisted"), icon: .link)
        case .linkOnly: InfoNote(tr("invite.linkOnly"), icon: .link)
        case .code:
            InfoNote(tr("invite.code"), icon: .key, actionTitle: code == nil ? nil : tr("invite.code.copy")) {
                guard let code else { return }
                UIPasteboard.general.string = code
                Haptics.play(.success)
                toasts.success(tr("invite.code.copied"))
            }
        case .accountOnly: InfoNote(tr("invite.accountOnly"), icon: .person)
        }
    }
}

#if DEBUG
#Preview("Share a game") {
    if let game = RoomSamples.game {
        Color.clear.sheet(isPresented: .constant(true)) { GameShareSheet(game: game, room: nil).roomPreviewSetting() }
    }
}

#Preview("Invite, large text, Arabic") {
    if let item = RoomSamples.items.first {
        GameShareSheet(game: item.game, room: GameShareRoom(id: item.room.id, name: item.room.name))
            .roomPreviewSetting()
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.dynamicTypeSize, .accessibility3)
    }
}
#endif
