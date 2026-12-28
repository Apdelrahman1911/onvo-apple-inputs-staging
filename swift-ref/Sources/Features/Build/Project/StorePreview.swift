import SwiftUI

/// The game as the Store would show it, before anybody can see it there: its page, and its card between other games.
struct StorePreview: View {
    let project: Project
    @Namespace private var pictures
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private var game: Game {
        let user = app.status?.user
        return Game(preview: project, creator: user?.username ?? "",
                    creatorProfile: GameCreator(id: user?.id ?? "", displayName: user?.displayName, avatarUrl: user?.avatarUrl))
    }

    var body: some View {
        let game = game, title = GamePageText.title(game)
        NavigationStack {
            GeometryReader { screen in
                ScrollView {
                    VStack(spacing: 0) {
                        VStack(spacing: 0) {
                            GameArtHeader(game: game, width: screen.size.width, topInset: screen.safeAreaInsets.top) {}
                            VStack(spacing: 20) {
                                GameTitleBlock(game: game, model: GamePageModel(game: game.id, card: game, api: app.api)) {}
                                OnvoButton(tr("games.play"), icon: .play, size: .large, fullWidth: true) {}
                            }
                            .padding(.horizontal, OnvoSpacing.page)
                            .padding(.top, -GameArtHeader.overlap)
                            .frame(maxWidth: 720)
                        }
                        .padding(.bottom, OnvoSpacing.xl)
                        .frame(width: screen.size.width)
                        .onArtColors(game.cover, title: title)
                        VStack(spacing: OnvoSpacing.shelf) {
                            let description = GamePageText.description(game)
                            if !description.isEmpty {
                                Text(verbatim: description).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading).autoDirection(description).padding(.horizontal, OnvoSpacing.page)
                            }
                            GameScreenshots(game: game, pictures: pictures) { _ in }
                            shelf(game)
                        }
                        .padding(.top, OnvoSpacing.xl)
                        .padding(.bottom, OnvoSpacing.section)
                        .frame(maxWidth: 720)
                        .frame(width: screen.size.width)
                        .pageOverArt()
                    }
                    // It is a picture of the page. Nothing in it does anything.
                    .allowsHitTesting(false)
                }
                .ignoresSafeArea(.container, edges: .top)
            }
            .background(OnvoColor.canvas.ignoresSafeArea())
            .navigationTitle(tr("studio.store.preview"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Label(tr("common.close"), onvo: .close) }.tint(OnvoColor.text) }
            }
        }
        .presentationDetents([.large])
    }

    /// Between two empty places, as large as on a shelf.
    private func shelf(_ game: Game) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(tr(game.category.shelfKey)).padding(.horizontal, OnvoSpacing.page)
            // Wider than the screen, like the shelf itself.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: StoreLayout.gutter) {
                    GameCard(game: game, section: "preview").frame(width: StoreLayout.smallCard)
                    ForEach(0..<2, id: \.self) { _ in SkeletonGameCard().frame(width: StoreLayout.smallCard) }
                }
            }
            .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
        }
    }
}
