import SwiftUI
import OnvoPlay

/// What the room plays. Its host can take everybody to another game from here.
struct SwitchGameRow: View {
    let ui: PlayerUI
    @State private var isChoosing = false

    var body: some View {
        Button { isChoosing = true } label: {
            HStack(spacing: OnvoSpacing.md) {
                PlayerThumbnail(game: ui.game, title: ui.title, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("player.switch.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                    Text(tr("player.switch.now", ["game": ui.title])).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .lineLimit(1, large: 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(OnvoSpacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .cardSurface(isRaised: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $isChoosing) { SwitchGameSheet(ui: ui).preferredColorScheme(.dark) }
    }
}

/// The host picks the next game for the whole room.
private struct SwitchGameSheet: View {
    let ui: PlayerUI
    @Environment(AppModel.self) private var app

    var body: some View { SwitchGameList(ui: ui, model: GamePickerModel(api: app.api, first: .invite)) }
}

private struct SwitchGameList: View {
    let ui: PlayerUI
    @State private var model: GamePickerModel
    @State private var text = ""
    @State private var choice: Game?
    @State private var isSwitching = false
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    init(ui: PlayerUI, model: @autoclosure @escaping () -> GamePickerModel) {
        self.ui = ui
        _model = State(initialValue: model())
    }

    /// Everything else to play in a room, first what fits this one. A private link is only for whoever has it.
    private var games: [Game] {
        let others = model.visible.filter { $0.id != ui.game.id && !$0.isLink }
        return others.filter { barrier($0) == nil } + others.filter { barrier($0) != nil }
    }

    private func barrier(_ game: Game) -> SwitchBarrier? { ui.room.flatMap { SwitchBarrier(game, in: $0) } }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("player.switch.title"), subtitle: tr("player.switch.note"))
            VStack(spacing: OnvoSpacing.md) {
                SearchField(text: $text, prompt: tr("inbox.picker.search"), isLoading: !text.isEmpty && model.isSearching)
                if let problem { InfoNote(problem, icon: .alert, tone: .danger).transition(.opacity) }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.bottom, OnvoSpacing.sm)
            .readableWidth()
            ScrollView { list.readableWidth() }
                .scrollDismissesKeyboard(.immediately)
        }
        .disabled(isSwitching)
        .overlay { if isSwitching { progress } }
        .background(OnvoColor.sheet)
        .onvoAnimation(OnvoMotion.control, value: problem)
        .onvoAnimation(OnvoMotion.fade, value: isSwitching)
        .interactiveDismissDisabled(isSwitching)
        .confirmationDialog(tr("player.switch.ask", ["game": choice.map(PlayerText.title) ?? ""]),
                            isPresented: Binding(get: { choice != nil }, set: { if !$0 { choice = nil } }),
                            titleVisibility: .visible, presenting: choice) { game in
            Button(tr("player.switch.confirm")) { change(to: game) }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("player.switch.body", count: ui.room?.connectedPlayers ?? 1))
        }
        .onChange(of: text) { _, text in model.search(text) }
        // Somebody else may be the host by now.
        .onChange(of: ui.room?.canSwitchGame) { if $1 != true, !isSwitching { dismiss() } }
        .task { await model.load() }
    }

    private var progress: some View {
        VStack(spacing: OnvoSpacing.md) {
            ProgressView()
            Text(tr("player.switch.status")).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
        }
        .padding(OnvoSpacing.xl)
        .glass(.regular, in: RoundedRectangle.onvo(OnvoRadius.xxl))
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }

    @ViewBuilder
    private var list: some View {
        if case .failed(let error) = model.games.phase {
            EmptyState(icon: .offline, title: tr("inbox.picker.gamesError"),
                       message: FailureText(error, isOnline: NetworkStatus.shared.isOnline).message) {
                OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary) { Task { await model.load() } }
            }
        } else if games.isEmpty, model.isSearching {
            PosterGrid { ForEach(0 ..< 6, id: \.self) { _ in RoomCardSkeleton(style: .poster) } }.skeleton()
        } else if games.isEmpty {
            EmptyState(icon: .games, title: tr(text.isEmpty ? "inbox.picker.noGames" : "inbox.picker.noMatches"))
        } else {
            PosterGrid {
                ForEach(games) { game in
                    HostGameTile(game: game, hint: tr("player.switch.confirm"), barrier: barrier(game)) {
                        Haptics.play(.select)
                        problem = nil
                        choice = game
                    }
                    .onAppear { if game.id == games.last?.id, let last = model.games.items.last { model.games.loadMore(after: last) } }
                }
            }
            if model.games.isLoadingMore { ProgressView().padding(OnvoSpacing.lg) }
        }
    }

    /// The sheet goes with the old game: the room tells everybody at once, the host too.
    private func change(to game: Game) {
        isSwitching = true
        Task {
            do {
                try await ui.session.switchGame(to: game)
                // The message of the room can get lost. Then the lost connection brings it.
                try? await Task.sleep(for: .seconds(8))
            } catch {
                problem = PlayerText.error(error, inRoom: true)
                Haptics.play(.failure)
            }
            isSwitching = false
        }
    }
}
