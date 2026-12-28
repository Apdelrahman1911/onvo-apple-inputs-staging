import SwiftUI

/// Chooses a game to share, as itself, as an invitation or as one of its open rooms.
///
///     .sheet(isPresented: $picks) { GamePicker(allowsRooms: true) { draft.game = $0 } }
///
/// It closes itself after a choice.
struct GamePicker: View {
    private let title: String
    private let prompt: String
    private let allowsRooms: Bool
    private let first: GamePickerModel.Section
    private let chat: String?
    private let onSend: (Game, GameSending) -> Void
    private let onPick: (GameRef) -> Void
    @Environment(AppModel.self) private var app

    /// - Parameters:
    ///   - title: nil says that something is shared.
    ///   - prompt: stands in the empty search field.
    ///   - allowsRooms: also offers invitations and open rooms, not only games.
    ///   - first: the section that is open at the start. Only with `allowsRooms`.
    init(_ title: String? = nil, prompt: String? = nil, allowsRooms: Bool, first: GamePickerModel.Section = .games,
         onPick: @escaping (GameRef) -> Void) {
        self.title = title ?? tr(allowsRooms ? "inbox.composer.attach" : "feed.prompt.game")
        self.prompt = prompt ?? tr("inbox.picker.search")
        self.allowsRooms = allowsRooms
        self.first = allowsRooms ? first : .games
        self.onPick = onPick
        chat = nil
        onSend = { _, _ in }
    }

    /// For a chat with a person or a group. A game with rooms asks how it should go out.
    init(for chat: String, onSend: @escaping (Game, GameSending) -> Void, onRoom: @escaping (GameRef) -> Void) {
        title = tr("inbox.composer.attach")
        prompt = tr("inbox.picker.search")
        allowsRooms = true
        first = .games
        self.chat = chat
        self.onSend = onSend
        onPick = onRoom
    }

    var body: some View {
        GamePickerList(model: GamePickerModel(api: app.api, first: first), title: title, prompt: prompt, allowsRooms: allowsRooms,
                       chat: chat, onSend: onSend, onPick: onPick)
    }
}

private struct GamePickerList: View {
    @State private var model: GamePickerModel
    private let title: String
    private let prompt: String
    private let allowsRooms: Bool
    private let chat: String?
    private let onSend: (Game, GameSending) -> Void
    private let onPick: (GameRef) -> Void
    @State private var text = ""
    @State private var asked: Game?
    /// Rooms with a free seat, of the games in the list.
    @State private var open: LoadState<[RoomItem]> = .idle
    @Environment(RoomBoard.self) private var rooms
    @Environment(\.dismiss) private var dismiss

    init(model: @autoclosure @escaping () -> GamePickerModel, title: String, prompt: String, allowsRooms: Bool, chat: String?,
         onSend: @escaping (Game, GameSending) -> Void, onPick: @escaping (GameRef) -> Void) {
        _model = State(initialValue: model())
        self.title = title
        self.prompt = prompt
        self.allowsRooms = allowsRooms
        self.chat = chat
        self.onSend = onSend
        self.onPick = onPick
    }

    /// In a chat there is no invitation without a room, because everybody in it can be asked at once.
    private var sections: [Choice<GamePickerModel.Section>] {
        [Choice(.games, tr("inbox.picker.games"))] + (chat == nil ? [Choice(.invite, tr("inbox.picker.invite"))] : [])
            + [Choice(.rooms, tr("inbox.picker.rooms"))]
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title)
            VStack(spacing: OnvoSpacing.md) {
                SearchField(text: $text, prompt: prompt, isLoading: !text.isEmpty && model.isSearching)
                if allowsRooms {
                    SegmentedPills(selection: $model.choice, choices: sections, fullWidth: true)
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.bottom, OnvoSpacing.sm)
            .readableWidth()
            ScrollView { list.readableWidth() }
                .scrollDismissesKeyboard(.immediately)
        }
        .background(OnvoColor.sheet)
        .sheet(item: $asked) { game in SendGameSheet(game: game, name: chat ?? "") { send(game, $0) } }
        .onChange(of: text) { _, text in model.search(text) }
        .task { await model.load() }
        .task(id: Look(section: model.section, games: model.visible.map(\.id))) { await findRooms(isRefresh: false) }
        .whileVisible(every: RoomPace.step) { await findRooms(isRefresh: true) }
    }

    private struct Look: Equatable {
        let section: GamePickerModel.Section
        let games: [String]
    }

    private func findRooms(isRefresh: Bool) async {
        guard model.section == .rooms else { return }
        let games = Array(model.visible.prefix(GameLimits.directoryGames))
        guard !games.isEmpty else { return }
        if !isRefresh { open.begin() }
        do {
            guard let entries = try await rooms.directory(games, isRefresh: isRefresh), !Task.isCancelled else { return }
            open = .loaded(RoomItem.arranged(RoomItem.pair(entries, with: games).filter { $0.room.hasOpenSeat }))
        } catch {
            if !isRefresh { open.finish(.failure(error)) }
        }
    }

    @ViewBuilder
    private var list: some View {
        let games = model.visible
        if case .failed(let error) = model.games.phase {
            failure(error)
        } else if games.isEmpty, model.isSearching {
            skeleton
        } else if games.isEmpty {
            empty
        } else if model.section == .rooms {
            openRooms
        } else {
            PosterGrid {
                ForEach(games) { game in
                    HostGameTile(game: game, hint: title) { tapped(game) }
                        .onAppear { model.games.loadMore(after: game) }
                }
            }
            if model.games.isLoadingMore { ProgressView().padding(OnvoSpacing.lg) }
            if let error = model.games.moreError { InlineErrorState(error: error) { Task { await model.games.loadMore() } } }
        }
    }

    @ViewBuilder
    private var openRooms: some View {
        switch open {
        case .idle, .loading: skeleton
        case .failed(let error): failure(error)
        case .loaded(let items) where items.isEmpty: empty
        case .loaded(let items):
            PosterGrid {
                ForEach(items) { item in
                    Button { pick(GameRef(item.game, kind: .room, room: item.id)) } label: { RoomPoster(room: item) }
                        .buttonStyle(.pressable)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(RoomWords.card(item, isInside: false))
                        .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    private var skeleton: some View {
        PosterGrid { ForEach(0 ..< 6, id: \.self) { _ in RoomCardSkeleton(style: .poster) } }.skeleton()
    }

    private func failure(_ error: APIError) -> some View {
        EmptyState(icon: .offline, title: tr(model.section == .rooms ? "inbox.picker.roomsError" : "inbox.picker.gamesError"),
                   message: FailureText(error, isOnline: NetworkStatus.shared.isOnline).message) {
            OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary) {
                Task {
                    await model.load()
                    await findRooms(isRefresh: false)
                }
            }
        }
    }

    @ViewBuilder
    private var empty: some View {
        if !text.isEmpty {
            EmptyState(icon: .search, title: tr("inbox.picker.noMatches")) {
                OnvoButton(tr("inbox.picker.clear"), kind: .secondary) { text = "" }
            }
        } else {
            EmptyState(icon: model.section == .rooms ? .door : .games,
                       title: tr(model.section == .rooms ? "inbox.picker.noRooms" : "inbox.picker.noGames"))
        }
    }

    private func send(_ game: Game, _ way: GameSending) {
        onSend(game, way)
        dismiss()
    }

    private func tapped(_ game: Game) {
        if chat != nil {
            if game.isMultiplayer { asked = game } else { send(game, .game) }
            return
        }
        pick(GameRef(game, kind: model.section == .invite ? .invite : .game))
    }

    private func pick(_ ref: GameRef) {
        Haptics.play(.select)
        onPick(ref)
        dismiss()
    }
}

#if DEBUG
#Preview("Game picker") {
    Color.clear.sheet(isPresented: .constant(true)) { GamePicker(allowsRooms: true) { _ in }.roomPreviewSetting() }
}
#endif
