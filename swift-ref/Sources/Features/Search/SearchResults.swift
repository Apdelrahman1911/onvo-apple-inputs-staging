import SwiftUI

/// Everything that was found: the best game large, the next ones with their pictures, and people.
struct SearchResults: View {
    let model: SearchModel

    private static let gameCount = 4, personCount = 3
    private var taps = GameTaps()
    private var actions = PeopleActions()

    init(model: SearchModel) { self.model = model }

    var body: some View {
        let games = model.games.ranked(model.games.list.items.filter(taps.shows))
        let people = PeopleSearch.ranked(model.people.results ?? [], for: model.query, viewer: actions.viewer) { actions.state($0) == .following }
        let isSettled = model.hasGames && model.hasPeople
        let leadsWithPeople = model.leadsWithPeople(people, games)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: OnvoSpacing.shelf) {
                if model.hasPeople { SearchMissingHandle(model: model) }
                if games.isEmpty, people.isEmpty {
                    if isSettled { nothing } else { waiting }
                } else if leadsWithPeople {
                    section(people, leads: true)
                    section(games, leads: false)
                } else {
                    section(games, leads: true)
                    section(people, leads: false)
                }
            }
            .padding(.top, OnvoSpacing.md)
            .padding(.bottom, OnvoSpacing.xl)
            .readableWidth()
            .opacity(isSettled || (games.isEmpty && people.isEmpty) ? 1 : 0.5)
            .onvoAnimation(OnvoMotion.fade, value: isSettled)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder
    private func section(_ games: [Game], leads: Bool) -> some View {
        if !games.isEmpty {
            let best = leads ? model.games.bestMatch(in: games) : nil
            let hasMore = games.count > Self.gameCount || model.games.list.hasMore
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    header(tr("games.title"), more: hasMore ? .games : nil)
                    ForEach(games.prefix(Self.gameCount)) { SearchGameHit(game: $0, isBest: $0.id == best?.id) }
                }
                if games.count == 1, !hasMore, let best { SimilarGames(game: best) }
            }
        }
    }

    @ViewBuilder
    private func section(_ people: [Author], leads: Bool) -> some View {
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
                header(tr("search.people"), more: people.count > Self.personCount ? .people : nil)
                PeopleHits(people: Array(people.prefix(Self.personCount)), leads: leads, model: model)
                    .padding(.horizontal, OnvoSpacing.page)
            }
        }
    }

    @ViewBuilder
    private func header(_ title: String, more: SearchModel.Scope?) -> some View {
        Group {
            if let more {
                SectionHeader(title, actionTitle: tr("people.seeAll")) { model.choose(more) }
            } else {
                SectionHeader(title)
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            SkeletonGameCard()
            ForEach(0..<3, id: \.self) { _ in SkeletonGameRow() }
        }
        .skeleton()
        .padding(.horizontal, OnvoSpacing.page)
    }

    @ViewBuilder
    private var nothing: some View {
        let hasFailed = if case .failed = model.games.list.phase { true } else { model.people.error != nil }
        if hasFailed {
            let isOnline = NetworkStatus.shared.isOnline
            EmptyState(art: isOnline ? .broken : .offline, title: tr(isOnline ? "search.error" : "people.offline")) {
                OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary) {
                    model.people.retry()
                    Task { await model.games.refresh() }
                }
            }
        } else {
            EmptyState(art: .search, title: tr("search.none", ["query": model.query]), message: tr("search.noneHint"))
        }
    }
}

/// A game that was found. The one that was meant is a large card with more of its pictures below it, the others
/// are rows.
struct SearchGameHit: View {
    let game: Game
    let isBest: Bool
    private var taps = GameTaps()

    init(game: Game, isBest: Bool) {
        self.game = game
        self.isBest = isBest
    }

    /// The card shows the first picture already.
    private var shots: [String] {
        guard isBest else { return [] }
        let shots = game.images.dropFirst()
        return shots.count > 1 ? Array(shots.prefix(6)) : []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isBest ? OnvoSpacing.md : OnvoSpacing.xs) {
            Group {
                if isBest {
                    GameCard(game: game, section: "search", size: .large, tag: tr("games.search.best"))
                } else {
                    GameRow(game: game, section: "search")
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            if !shots.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: OnvoSpacing.sm) {
                        ForEach(Array(shots.enumerated()), id: \.offset) { _, shot in
                            Button { taps.open(game) } label: {
                                CoverImage(shot, title: GamePageText.title(game), radius: OnvoRadius.lg).frame(width: 232)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
                .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
                .frame(height: 232 / CoverRatio.wide.value)
                .accessibilityHidden(true)
                .padding(.bottom, OnvoSpacing.sm)
            }
        }
    }
}

/// People that were found. The one that was meant comes first and is a large card.
private struct PeopleHits: View {
    let people: [Author]
    let leads: Bool
    let model: SearchModel

    var body: some View {
        let best = leads ? people.first.flatMap { $0.id == model.named?.id || people.count == 1 ? $0 : nil } : nil
        if let best { SearchPersonHit(person: best, model: model).padding(.vertical, OnvoSpacing.sm) }
        ForEach(people.filter { $0.id != best?.id }) { SearchPersonRow(person: $0, model: model) }
    }
}

/// The way to a username that is not among the results.
private struct SearchMissingHandle: View {
    let model: SearchModel

    var body: some View {
        if model.named == nil, let handle = model.handle {
            SearchHandleRow(handle: handle, model: model).padding(.horizontal, OnvoSpacing.page)
        }
    }
}

/// Only people, all of them.
struct SearchPeople: View {
    let model: SearchModel
    private var actions = PeopleActions()

    init(model: SearchModel) { self.model = model }

    var body: some View {
        let people = PeopleSearch.ranked(model.people.results ?? [], for: model.query, viewer: actions.viewer) { actions.state($0) == .following }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if model.hasPeople { SearchMissingHandle(model: model) }
                if !people.isEmpty {
                    PeopleHits(people: people, leads: true, model: model)
                        .padding(.horizontal, OnvoSpacing.page)
                        .opacity(model.hasPeople ? 1 : 0.5)
                } else if model.people.error != nil {
                    let isOnline = NetworkStatus.shared.isOnline
                    EmptyState(art: isOnline ? .broken : .offline, title: tr(isOnline ? "people.error" : "people.offline")) {
                        OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary) { model.people.retry() }
                    }
                } else if model.hasPeople {
                    EmptyState(art: .search, title: tr("people.none"), message: tr("people.noneHint"))
                } else {
                    SkeletonList(6) { SkeletonRow(avatar: 44) }.padding(.horizontal, OnvoSpacing.page)
                }
            }
            .padding(.vertical, OnvoSpacing.sm)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.immediately)
    }
}
