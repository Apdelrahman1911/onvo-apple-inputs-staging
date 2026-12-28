import SwiftUI

/// The end of a list: more is coming, or the next page failed and what is there stays.
struct ProfileListEnd<Item: Identifiable & Sendable>: View where Item.ID: Sendable {
    let list: PagedList<Item>

    var body: some View {
        if let error = list.moreError {
            InlineErrorState(error: error) { Task { await list.loadMore() } }
        } else if list.isLoadingMore {
            ProgressView().frame(maxWidth: .infinity, minHeight: 60).accessibilityLabel(tr("common.loading"))
        }
    }
}

/// The games of this person, the pinned ones first.
struct ProfileGamesGrid: View {
    let games: ProfileGames
    let list: PagedList<Game>
    let isSelf: Bool

    @Environment(\.dynamicTypeSize) private var textSize
    @State private var pinning: Game?

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: StoreLayout.gutter) {
                ForEach(games.shown) { game in
                    GameCard(game: game, section: "profile-games")
                        .overlay(alignment: .topLeading) { pin(game).padding(3) }
                        .onAppear { list.loadMore(after: game) }
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            ProfileListEnd(list: list)
        }
        .padding(.top, OnvoSpacing.lg)
        .frame(maxWidth: OnvoSize.wide)
        .frame(maxWidth: .infinity)
        .sheet(item: $pinning) { PinGameSheet(game: $0, pins: games.pins) }
    }

    private var columns: [GridItem] {
        if textSize.isAccessibilitySize { return [GridItem(.flexible())] }
        return [GridItem(.adaptive(minimum: 158, maximum: 260), spacing: StoreLayout.gutter, alignment: .top)]
    }

    @ViewBuilder
    private func pin(_ game: Game) -> some View {
        let isPinned = games.pins.contains { $0.id == game.id }
        if isSelf {
            IconButton(.pin, label: tr(isPinned ? "profile.pin.edit" : "profile.games.pin"), surface: .clearGlass,
                       isOn: isPinned, tint: OnvoColor.lemon, size: 32) { pinning = game }
        } else if isPinned {
            Icon(.pin, filled: true, size: 16)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(OnvoColor.lemon)
                .frame(width: 32, height: 32)
                .glass(.clear, in: Circle())
                .padding(6)
                .accessibilityLabel(tr("profile.games.pinnedMark"))
        }
    }

}

/// An empty tab says what belongs there, and leads to it.
struct ProfileEmpty: View {
    let tab: ProfileTab
    let profile: Profile
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    var body: some View {
        switch (tab, profile.isSelf) {
        case (.saved, _):
            EmptyState(art: .bookmarks, title: tr("profile.empty.saved.title"), message: tr("profile.empty.saved.text")) {
                OnvoButton(tr("profile.empty.saved.action"), kind: .secondary) { router.open(nil, in: .home) }
            }
        case (_, true):
            EmptyState(art: .timeline, title: tr("profile.empty.own.title"), message: tr("profile.empty.own.text")) {
                VStack(spacing: OnvoSpacing.sm) {
                    OnvoButton(tr("profile.empty.own.write"), icon: .compose) { router.present(.compose(ComposeDraft())) }
                    ShareGameButton(icon: .games, title: tr("profile.empty.own.game"), allowsRooms: false, look: .words)
                }
            }
        case (_, false):
            EmptyState(art: .timeline, title: tr("profile.empty.posts.title"),
                       message: tr("profile.empty.posts.text", ["username": profile.username])) {
                OnvoButton(tr("dm.message"), icon: .chat, kind: .secondary) {
                    router.asMember(.messages) {
                        router.open(.direct(ChatPeer(handle: profile.username, author: profile.author)))
                    }
                }
            }
        }
    }
}
