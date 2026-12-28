import SwiftUI

/// Before anybody types: what they looked for last, and ideas.
struct SearchStart: View {
    let model: SearchModel

    private var taps = GameTaps()
    @Environment(AppModel.self) private var app

    init(model: SearchModel) { self.model = model }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.shelf) {
                if !NetworkStatus.shared.isOnline {
                    InfoNote(tr("people.offline"), icon: .offline).padding(.horizontal, OnvoSpacing.page)
                }
                if !model.recent.isEmpty || !model.opened.people.isEmpty { SearchRecents(model: model) }
                genres
                popular
                topics
            }
            .padding(.top, OnvoSpacing.sm)
            .padding(.bottom, OnvoSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .readableWidth(OnvoSize.wide)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    // MARK: Games

    private static let tile = CGSize(width: 164, height: 96)

    @ViewBuilder
    private var genres: some View {
        let shelves = (model.genres.shelves ?? []).filter { $0.category != nil && $0.items.contains(where: taps.shows) }
        if !shelves.isEmpty || !model.genres.isSettled {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SectionHeader(tr("search.browse")).padding(.horizontal, OnvoSpacing.page)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: Array(repeating: GridItem(.fixed(Self.tile.height), spacing: 10), count: 2), spacing: 10) {
                        if shelves.isEmpty {
                            ForEach(0..<6, id: \.self) { _ in SkeletonBox(radius: OnvoRadius.xl).frame(width: Self.tile.width) }
                        } else {
                            ForEach(shelves) { shelf in
                                if let genre = shelf.category { tile(genre, shelf.items.first { taps.shows($0) && $0.cover?.isEmpty == false }) }
                            }
                        }
                    }
                    .frame(height: 2 * Self.tile.height + 10)
                }
                .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
            }
        }
    }

    /// The art of its most played game.
    private func tile(_ genre: GameCategory, _ game: Game?) -> some View {
        Button { app.router.open(.genre(genre)) } label: {
            MeltingArt(game?.cover, title: tr(genre.titleKey), aspect: Self.tile.width / Self.tile.height, start: 0.2)
                .frame(width: Self.tile.width, height: Self.tile.height)
                .overlay(alignment: .bottomLeading) {
                    Text(tr(genre.titleKey))
                        .onvoFont(.callout, weight: .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, OnvoSpacing.md)
                        .padding(.bottom, 10)
                }
                .foregroundStyle(.white)
                .onvoCorners(OnvoRadius.xl)
                .artEdge(OnvoRadius.xl)
                .contentShape(RoundedRectangle.onvo(OnvoRadius.xl))
                .environment(\.colorScheme, .dark)
        }
        .buttonStyle(.pressable)
    }

    @ViewBuilder
    private var popular: some View {
        let games = model.popular.games.filter(taps.shows).prefix(4)
        if !games.isEmpty {
            VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
                SectionHeader(tr("search.suggestedGames"))
                ForEach(games) { GameRow(game: $0, section: "search-start") }
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
    }

    // MARK: Posts

    private var topics: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            SectionHeader(tr("search.topics")).padding(.horizontal, OnvoSpacing.page)
            ChipRow {
                ForEach(Category.featured) { topic in
                    Chip(topic.title, icon: topic.icon) { app.router.open(.category(slug: topic.rawValue)) }
                }
            }
        }
    }
}

/// The faces that were opened from here, and the last words.
private struct SearchRecents: View {
    let model: SearchModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("people.recent")) {
                Button(tr("people.clearRecent")) {
                    withOnvoAnimation {
                        model.words.clear()
                        model.opened.clear()
                    }
                }
                .onvoLabelFont(.meta, weight: .semibold)
                .foregroundStyle(OnvoColor.textSecondary)
                .buttonStyle(.pressable)
                .frame(minHeight: 28)
            }
            .padding(.horizontal, OnvoSpacing.page)
            if !model.opened.people.isEmpty { faces }
            if !model.recent.isEmpty { words }
        }
    }

    private var words: some View {
        ChipRow {
            ForEach(model.recent, id: \.self) { word in
                Chip(word, icon: .clock) { model.submit(word) }
                    .contextMenu {
                        DangerButton(tr("games.search.recent.remove", ["query": word]), onvo: .close) { withOnvoAnimation { model.words.remove(word) } }
                    }
            }
        }
    }

    private var faces: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: OnvoSpacing.md) {
                ForEach(model.opened.people) { person in
                    Button { router.open(person, from: model) } label: {
                        VStack(spacing: 6) {
                            Avatar(url: person.avatarUrl, name: person.name, size: 60)
                            MemberName(person.name, badges: person.badgeMarks, style: .caption).foregroundStyle(OnvoColor.textSecondary)
                        }
                        .frame(width: 68)
                    }
                    .buttonStyle(.pressable)
                    .contextMenu {
                        DangerButton(tr("people.forget", ["name": person.name]), onvo: .close) { withOnvoAnimation { model.opened.forget(person) } }
                    }
                }
            }
        }
        .contentMargins(.horizontal, OnvoSpacing.page - 4, for: .scrollContent)
    }
}
