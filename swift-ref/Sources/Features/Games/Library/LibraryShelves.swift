import SwiftUI

/// Saved games and recently played ones. Rows on a phone, a grid where there is room.
struct LibraryShelves: View {
    let model: LibraryModel
    @Binding var shelf: AppLink.LibraryShelf
    let isVisible: Bool
    var topSignal = 0

    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var taps = GameTaps()

    private struct Visit: Hashable {
        let isVisible: Bool
        let shelf: AppLink.LibraryShelf
        let account: ObjectIdentifier
    }

    init(model: LibraryModel, shelf: Binding<AppLink.LibraryShelf>, isVisible: Bool, topSignal: Int = 0) {
        self.model = model
        _shelf = shelf
        self.isVisible = isVisible
        self.topSignal = topSignal
    }

    private var games: GameListModel { model.list(shelf) }

    var body: some View {
        Group {
            if !app.isMember {
                guest
            } else if sizeClass == .regular {
                grid
            } else {
                LibraryList(model: games, topSignal: topSignal) { top } empty: { empty }
            }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .savedShelf(model.saved, isVisible: isVisible && shelf == .saved)
        .task(id: Visit(isVisible: isVisible, shelf: shelf, account: app.session.id)) {
            guard isVisible, app.isMember else { return }
            // Not one after the other: the shelf must not wait for the list of blocked people.
            async let blocked: Void = app.session.games.loadBlocked()
            await model.open(shelf, plays: app.session.games.justPlayed)
            await blocked
        }
        .onChange(of: model.saved.list.isEmpty) { _, isEmpty in
            if isEmpty { Task { await model.suggest() } }
        }
    }

    private var grid: some View {
        GameGridPage(model: games, section: "library-\(shelf.rawValue)", topSignal: topSignal) {
            await games.refresh()
        } top: { layout in
            // The tabs have the page margin already.
            VStack(spacing: OnvoSpacing.sm) {
                top
                if shelf == .saved { SavedPostsLink().padding(.horizontal, OnvoSpacing.page) }
            }
            .padding(.horizontal, layout.margin - OnvoSpacing.page)
        } empty: {
            empty
        }
        .id(shelf)
    }

    private var top: some View {
        VStack(spacing: OnvoSpacing.sm) {
            PlainTabs(selection: $shelf, choices: [Choice(.saved, tr("games.library.saved")),
                                                      Choice(.played, tr("games.library.played"))])
            if !games.list.items.isEmpty { OfflineBanner(tr("games.offline.saved")) }
        }
        .padding(.top, OnvoSpacing.sm)
    }

    private var guest: some View {
        ScrollView {
            EmptyState(art: .bookmarks, title: tr("games.library.signIn"), message: tr("games.library.signIn.body")) {
                OnvoButton(tr("auth.login.submit")) { app.router.asMember(.library) {} }
            }
            .containerRelativeFrame(.vertical, alignment: .center) { height, _ in max(height * 0.8, 0) }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private var empty: some View {
        switch shelf {
        case .saved:
            VStack(spacing: OnvoSpacing.sm) {
                EmptyState(art: .bookmarks, title: tr("games.library.saved.empty.title"),
                           message: tr("games.library.saved.empty.body")) { browse }
                suggestions
            }
        case .played:
            EmptyState(art: .games, title: tr("games.library.played.empty.title"),
                       message: tr("games.library.played.empty.body")) { browse }
        }
    }

    private var browse: some View {
        OnvoButton(tr("games.library.browse"), icon: .store) { app.router.open(AppLink.store(category: nil)) }
    }

    @ViewBuilder
    private var suggestions: some View {
        let games = model.suggestions.games.filter(taps.shows).prefix(3)
        if !games.isEmpty {
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                SectionHeader(tr("games.library.saved.empty.try"))
                ForEach(games) { SuggestionRow(game: $0) }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .readableWidth()
        }
    }
}

/// A new game with one obvious thing to do: save it.
private struct SuggestionRow: View {
    let game: Game
    private var taps = GameTaps()

    init(game: Game) { self.game = game }

    var body: some View {
        let isSaved = taps.isSaved(game)
        let source = "try/\(game.id)"
        HStack(spacing: OnvoSpacing.md) {
            Button { taps.open(game, from: source) } label: {
                HStack(spacing: OnvoSpacing.md) {
                    CoverImage(game.cover, title: GamePageText.title(game), ratio: .square, radius: OnvoRadius.lg)
                        .frame(width: 60)
                        .coverSource(source, radius: OnvoRadius.lg)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: GamePageText.title(game)).onvoFont(.headline).foregroundStyle(OnvoColor.text).lineLimit(2)
                            .multilineTextAlignment(.leading)
                        GameCreatorLine(game: game)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            IconButton(.bookmark, label: tr(isSaved ? "games.unsave" : "games.save") + ", " + GamePageText.title(game),
                       surface: .fill, isOn: isSaved, tint: OnvoColor.save) { taps.toggleSaved(game) }
        }
        .padding(.vertical, OnvoSpacing.xs)
        .gameMenu(game)
    }
}

#if DEBUG
#Preview("Library list") {
    LibraryList(model: GameListModel(.saved) { _ in GameSamples.source() }, topSignal: 0) { EmptyView() } empty: { EmptyView() }
        .gamePreviewSetting()
}

#Preview("Library for a guest") {
    let model = LibraryModel(saved: GameListModel(.saved) { _ in GameSamples.source() },
                             played: GameListModel(.played) { _ in GameSamples.source() }, suggestions: GameSamples.source())
    LibraryShelves(model: model, shelf: .constant(.saved), isVisible: true).gamePreviewSetting()
}
#endif
