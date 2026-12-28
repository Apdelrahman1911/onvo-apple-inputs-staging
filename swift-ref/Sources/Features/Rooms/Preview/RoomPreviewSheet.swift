import SwiftUI

/// One room before entering it, from every place that leads into one. It never joins by itself.
struct RoomPreviewSheet: View {
    let target: RoomTarget
    @Environment(RoomBoard.self) private var board

    var body: some View { RoomPreview(target: target, board: board).id(target.id) }
}

private struct RoomPreview: View {
    @State private var model: RoomPreviewModel
    @State private var isAskingToLeave = false
    @State private var isReporting = false
    @State private var contentHeight: CGFloat = 520
    @State private var barHeight: CGFloat = 76
    /// This sheet, for the entrance.
    @State private var watcher = UUID()
    @State private var network = NetworkStatus.shared
    @FocusState private var isTypingCode: Bool

    @Environment(RoomBoard.self) private var board
    @Environment(AppModel.self) private var app
    @Environment(PlayCenter.self) private var play
    @Environment(\.dismiss) private var dismiss

    init(target: RoomTarget, board: RoomBoard) {
        _model = State(initialValue: RoomPreviewModel(target: target, board: board))
    }

    private var entrance: RoomEntrance { board.entrance }
    private var isInside: Bool { play.session?.room?.id == model.target.id }
    private var isBusy: Bool { entrance.isBusy(model.goal) }
    private var action: RoomAction? { model.action(isMember: app.isMember, isInside: isInside) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 0) {
                    RoomPreviewHeader(model: model, isReporting: $isReporting) { dismiss() }
                    RoomPreviewTitle(model: model)
                        .padding(.horizontal, OnvoSpacing.page)
                        .padding(.top, -RoomPreviewHeader.overlap)
                }
                .padding(.bottom, 20)
                .onArtColors(model.game?.cover, title: model.game?.title ?? "")
                VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                    RoomPreviewFacts(model: model, retry: refresh)
                    if isBusy {
                        RoomJoinStatus(state: entrance.state) { entrance.cancel(play) }
                    } else {
                        choices
                    }
                    if model.isGone { RoomPreviewOthers(items: model.others) }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.top, 20)
                .padding(.bottom, OnvoSpacing.lg)
                .frame(maxWidth: .infinity)
                .pageOverArt(OnvoColor.sheet)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .ignoresSafeArea(edges: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bar.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.height(contentHeight + barHeight), .large])
        .presentationDragIndicator(.hidden)
        .onvoAnimation(value: isBusy)
        .onvoAnimation(value: model.isGone)
        .roomReports()
        .sheet(isPresented: $isReporting) {
            if let game = model.game { RoomReportSheet(game: game, room: model.target.id, name: model.room?.name ?? "") }
        }
        .confirmationDialog(leaveQuestion, isPresented: $isAskingToLeave, titleVisibility: .visible) {
            Button(tr("shell.switchGame.confirm"), role: .destructive) { enter() }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: {
            Text(tr("shell.switchGame.message"))
        }
        .whileVisible(every: RoomPace.step, id: app.isMember) { await reload() }
        .onChange(of: network.isOnline) { _, isOnline in
            if isOnline { refresh() }
        }
        .onChange(of: model.game?.id, initial: true) { if let game = model.game { play.prefetch(game) } }
        .onChange(of: entrance.refusal) { _, refusal in refused(refusal) }
        .onChange(of: entrance.arrival) { _, arrival in
            guard arrival?.goal == model.goal else { return }
            dismiss()
            entrance.stepInside(play)
        }
        .onAppear { entrance.watch(watcher, for: model.goal) }
        .onDisappear { entrance.unwatch(watcher, play) }
    }

    // MARK: Choices

    @ViewBuilder
    private var choices: some View {
        if let action, action != .gone {
            if model.needsCode(action) {
                OnvoTextField(tr("rooms.preview.code"), text: $model.code, hint: tr("rooms.preview.code.rule"),
                              error: model.hasWrongCode ? model.refusal : nil, isLatin: true)
                    .monospaced()
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .focused($isTypingCode)
                    .submitLabel(.join)
                    .onSubmit { if canPress(action) { press(action) } }
            }
            identity(action)
        }
        // A room that is gone says so once, above.
        if let refusal = model.refusal, !model.hasWrongCode, !model.isGone {
            InfoNote(refusal, icon: .alert, tone: .danger, actionTitle: model.missesCountry ? tr("settings.account.country") : nil) {
                // On top of what lies below, so the way back leads there.
                app.router.open(Route.settings(.account))
            }
        }
    }

    @ViewBuilder
    private func identity(_ action: RoomAction) -> some View {
        switch action {
        case .request, .join, .locked, .full, .hostAway:
            if app.isMember {
                // A switch, because two filled pills would look like more buttons above Join.
                GroupedSection(isRaised: true) {
                    ToggleRow(tr("rooms.preview.anonymous"), detail: tr("rooms.preview.anonymous.note"), icon: .incognito,
                              isOn: $model.isAnonymous)
                }
            } else {
                Hint(tr("rooms.preview.guest"), icon: .person)
            }
        case .back, .returnToSeat, .startHosting, .signIn, .gone:
            EmptyView()
        }
        if model.asksForNickname(action, isMember: app.isMember) {
            NicknameField(text: $model.nickname,
                          error: model.hasWrongNickname ? tr("player.error.invalid_guest_name") : nil)
                .transition(.opacity)
        }
    }

    // MARK: Bar

    private var bar: some View {
        RoomPreviewBar(model: model, action: action, isBusy: isBusy, isEnabled: action.map(canPress) ?? false, refresh: refresh) {
            if let action { press(action) }
        }
    }

    private func canPress(_ action: RoomAction) -> Bool {
        guard action.isEnabled, !isBusy, !model.isBlocked else { return false }
        if action.enters, !network.isOnline { return false }
        return !model.needsCode(action) || GameLimits.isRoomCode(model.code)
    }

    private func press(_ action: RoomAction) {
        guard model.checkNickname(action, isMember: app.isMember) else { return Haptics.play(.failure) }
        switch action {
        case .back:
            dismiss()
            play.expand()
        case .signIn:
            let (router, target) = (app.router, model.target)
            router.asMember(.join) { router.present(.roomPreview(target)) }
        case .returnToSeat, .startHosting, .request, .join:
            if RoomEntrance.roomToLeave(for: model.goal, play) != nil { isAskingToLeave = true } else { enter() }
        case .gone, .hostAway, .locked, .full:
            break
        }
    }

    private func enter() {
        guard let game = model.game, let action else { return }
        model.startsTrying()
        entrance.enter(.join(room: model.target.id, model.options(action, isMember: app.isMember)), of: game, play)
    }

    private func refused(_ refusal: RoomEntrance.Refusal?) {
        guard let refusal, refusal.goal == model.goal else { return }
        if model.refused(refusal) {
            Task {
                // The field comes back when the wait is off the screen.
                try? await Task.sleep(for: .milliseconds(80))
                isTypingCode = true
            }
        }
        if refusal.code == "country_restricted" { Task { await model.checkCountry(of: app.status?.user.id) } }
        refresh()
    }

    private func reload() async { await model.refresh(isMember: app.isMember) }
    private func refresh() { Task { await reload() } }

    private var leaveQuestion: String {
        tr("shell.switchGame.title", ["game": model.game.map(PlayerText.title) ?? ""])
    }
}

#if DEBUG
#Preview("Join") { sample(0) }
#Preview("Request") { sample(1) }
#Preview("Locked, large") { sample(3).dynamicTypeSize(.accessibility3) }

@MainActor private func sample(_ index: Int) -> some View {
    let item = RoomSamples.items[index]
    return RoomPreviewSheet(target: RoomTarget(id: item.id, game: GameTarget(item.game), room: item.room)).roomPreviewSetting()
}
#endif
