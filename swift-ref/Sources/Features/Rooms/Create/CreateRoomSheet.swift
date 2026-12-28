import SwiftUI

/// Opens a room. Without a game it starts with choosing one.
struct CreateRoomSheet: View {
    let game: GameTarget?
    @Environment(RoomBoard.self) private var board
    @Environment(InviteBoard.self) private var invites
    @Environment(AppModel.self) private var app

    /// An errand for another game was left behind by a sheet that has just closed.
    private var isForInvite: Bool { invites.errand.map { $0.game == game?.id && $0.needsPublicRoom } ?? false }

    var body: some View {
        if app.isMember {
            CreateRoom(game: game, board: board, api: app.api, needsPublicRoom: isForInvite)
        } else {
            VStack(spacing: 0) {
                SheetHeader(tr("rooms.create"))
                EmptyState(art: .rooms, title: tr("rooms.signInToHost")) {
                    OnvoButton(tr("rooms.signIn"), size: .large) {
                        let (router, game) = (app.router, game)
                        router.asMember(.host) { router.present(.createRoom(game)) }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .background(OnvoColor.sheet.ignoresSafeArea())
        }
    }
}

/// Lets the plans open for a topic with `sheet(item:)`.
extension MembershipFocus.Topic: Identifiable {
    var id: Self { self }
}

private struct CreateRoom: View {
    @State private var model: CreateRoomModel
    @State private var search: OnlineGameSearch
    @State private var isAskingToLeave = false
    /// On top of the form, which has to survive a look at the plans.
    @State private var plans: MembershipFocus.Topic?
    @State private var network = NetworkStatus.shared
    /// This sheet, for the entrance.
    @State private var watcher = UUID()
    @Environment(RoomBoard.self) private var board
    @Environment(InviteBoard.self) private var invites
    @Environment(AppModel.self) private var app
    @Environment(PlayCenter.self) private var play
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss

    init(game: GameTarget?, board: RoomBoard, api: OnvoAPI, needsPublicRoom: Bool) {
        _model = State(initialValue: CreateRoomModel(target: game, board: board, needsPublicRoom: needsPublicRoom))
        _search = State(initialValue: OnlineGameSearch(api: api))
    }

    /// Somebody who comes back from the plans may have a new one.
    private struct PlanKey: Hashable {
        let game: Game.ID?
        let isShowingPlans: Bool
    }

    private var entrance: RoomEntrance { board.entrance }
    private var isBusy: Bool { model.goal.map(entrance.isBusy) ?? false }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("rooms.create"))
            switch model.game {
            case .choosing: chooser
            case .loading: loading
            case .failed(let error): ErrorState(error) { Task { await model.retry() } }.frame(maxHeight: .infinity)
            case .ready(let game): form(game)
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .confirmationDialog(tr("shell.switchGame.title", ["game": model.chosen.map(PlayerText.title) ?? ""]),
                            isPresented: $isAskingToLeave, titleVisibility: .visible) {
            Button(tr("shell.switchGame.confirm"), role: .destructive, action: create)
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: {
            Text(tr("shell.switchGame.message"))
        }
        .sheet(item: $plans) { MembershipView(focus: MembershipFocus(topic: $0)) }
        .task { await model.load() }
        .task(id: PlanKey(game: model.chosen?.id, isShowingPlans: plans != nil)) {
            guard plans == nil else { return }
            if let game = model.chosen { play.prefetch(game) }
            await model.loadPlan(member: app.status?.user.id)
        }
        .onChange(of: entrance.refusal) { _, refusal in
            guard let refusal, refusal.goal == model.goal else { return }
            Task { await model.refused(refusal) }
        }
        .onChange(of: entrance.arrival) { _, arrival in
            guard let arrival, arrival.goal == model.goal else { return }
            let isErrand = invites.errand != nil
            if let code = model.form?.draft.code, model.form?.draft.visibility == .code { board.keep(code: code, of: arrival.room) }
            dismiss()
            entrance.stepInside(play, showsInvite: !isErrand)
        }
        .onAppear { entrance.watch(watcher, for: model.goal) }
        .onChange(of: model.goal) { _, goal in entrance.watch(watcher, for: goal) }
        .onDisappear { entrance.unwatch(watcher, play) }
    }

    // MARK: Game

    private var chooser: some View {
        VStack(spacing: 0) {
            SearchField(text: $search.text, prompt: tr("rooms.filter.searchGames"), isLoading: search.list.isRefreshing)
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.sm)
            ScrollView {
                if model.isSolo {
                    InfoNote(tr("rooms.paste.solo"), icon: .person).padding(OnvoSpacing.page)
                }
                OnlineGameList(search: search, isGrid: true) { game in
                    HostGameTile(game: game) { withOnvoAnimation { model.choose(game) } }
                } footer: {
                    HostFromLink { game in withOnvoAnimation { model.choose(game) } }
                        .padding(.horizontal, OnvoSpacing.page)
                        .padding(.vertical, OnvoSpacing.xl)
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .transition(.opacity)
    }

    private var loading: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            SkeletonBox(radius: OnvoRadius.xxl).aspectRatio(2, contentMode: .fit)
            ForEach(0..<4, id: \.self) { _ in
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                    SkeletonLine(width: 90)
                    SkeletonBox().frame(height: 52)
                }
            }
            Spacer()
        }
        .padding(OnvoSpacing.page)
        .skeleton()
    }

    // MARK: Form

    private func form(_ game: Game) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                gameCard(game)
                if isBusy {
                    RoomJoinStatus(state: entrance.state) { entrance.cancel(play) }
                } else {
                    if model.isAtLimit { HostedRooms(model: model, open: open, freed: press) }
                    if let form = Binding($model.form) {
                        NewRoomFields(form: form, benefits: model.benefits, ownCountry: model.country,
                                      isPublicOnly: model.needsPublicRoom) { plans = $0 }
                    }
                    RoomPlanNote(benefits: model.benefits) { plans = $0 }
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.sm)
            .frame(maxWidth: OnvoSize.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        .onvoAnimation(value: isBusy)
        .onvoAnimation(value: model.isAtLimit)
    }

    private func gameCard(_ game: Game) -> some View {
        GameBanner(game, name: PlayerText.title(of: game),
                  note: tr("games.card.players", count: game.capacity, ["range": GameFormat.players(game.manifest)])) {
            Spacer(minLength: 0)
            // An invitation belongs to its game.
            if invites.errand == nil, !isBusy {
                Button { withOnvoAnimation { model.changeGame() } } label: {
                    Text(tr("rooms.setup.changeGame"))
                        .onvoLabelFont(.meta, weight: .semibold)
                        .padding(.horizontal, OnvoSpacing.md)
                        .frame(minHeight: 34)
                        .background(.black.opacity(0.5), in: Capsule())
                        .touchHeight(from: 34)
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private var bar: some View {
        VStack(spacing: OnvoSpacing.sm) {
            if let refusal = model.refusal, !model.isAtLimit, !isBusy {
                Hint(refusal.text, icon: .alert, tone: .danger).frame(maxWidth: .infinity, alignment: .leading)
            } else if !network.isOnline {
                Hint(tr("player.error.offline_device"), icon: .offline, tone: .warning).frame(maxWidth: .infinity, alignment: .leading)
            }
            OnvoButton(tr(isBusy ? "rooms.setup.opening" : "rooms.create"), size: .large, fullWidth: true, isLoading: isBusy, action: press)
                .disabled(!canCreate)
        }
        .frame(maxWidth: OnvoSize.readable)
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.md)
        .frame(maxWidth: .infinity)
        .background(OnvoColor.sheet.ignoresSafeArea(edges: .bottom))
    }

    private var canCreate: Bool { model.form?.isReady == true && !isBusy && model.ending.isEmpty && network.isOnline }

    private func press() {
        guard canCreate, let goal = model.goal else { return }
        if RoomEntrance.roomToLeave(for: goal, play) != nil { isAskingToLeave = true } else { create() }
    }

    private func create() {
        guard let game = model.chosen, let form = model.form else { return }
        if let shows = form.showsOnProfile, form.draft.visibility == .listed { PresenceOffer.decide(shows, in: settings) }
        model.startsTrying()
        entrance.enter(.create(form.options(voiceIncluded: model.benefits?.voiceIncluded)), of: game, play)
    }

    /// Back into a room that stands in the way of a new one.
    private func open(_ room: OpenedRoom) {
        // An invitation or a chat waits for a new room, not for this one.
        invites.dropErrand()
        app.router.present(.roomPreview(RoomTarget(id: room.id, game: GameTarget(id: room.game))))
    }
}

#if DEBUG
#Preview("Choose") { CreateRoomSheet(game: nil).roomPreviewSetting() }
#Preview("Form") { CreateRoomSheet(game: RoomSamples.game.map { GameTarget($0) }).roomPreviewSetting() }
#endif
