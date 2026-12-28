import Foundation
import Observation
import SwiftUI

/// Popular games of the Store to start an idea from.
@MainActor
@Observable
final class RemixShelf {
    enum State { case loading, loaded([Game]), failed }

    private(set) var state = State.loading
    @ObservationIgnored private let api: OnvoAPI

    init(api: OnvoAPI) { self.api = api }

    func load(again: Bool = false) async {
        if case .loaded = state, !again { return }
        do {
            var query = GameQuery()
            query.sort = .popular
            let games = try await api.games.list(query, limit: 12).items
            state = .loaded(games.filter { !GameID.isLink($0.id) })
        } catch {
            // The page works without this shelf, so an older one stays and a missing one hides.
            if !(error is CancellationError), case .loading = state { state = .failed }
        }
    }
}

struct RemixRail: View {
    let shelf: RemixShelf
    let chosen: String?
    let onPick: (Game) -> Void
    @ScaledMetric(relativeTo: .subheadline) private var width: CGFloat = 200

    var body: some View {
        switch shelf.state {
        case .failed: EmptyView()
        case .loaded(let games) where games.isEmpty: EmptyView()
        default:
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SectionHeader(tr("studio.create.remix.title"), subtitle: tr("studio.create.remix.note")) { EmptyView() }
                    .padding(.horizontal, OnvoSpacing.page)
                    .readableWidth()
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: OnvoSpacing.md) { cards }
                }
                .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
            }
        }
    }

    private var side: CGFloat { min(width, 290) }

    @ViewBuilder
    private var cards: some View {
        if case .loaded(let games) = shelf.state {
            ForEach(games) { game in
                Button {
                    Haptics.play(.select)
                    onPick(game)
                } label: { card(game) }
                .buttonStyle(.pressable)
                .accessibilityAddTraits(game.id == chosen ? .isSelected : [])
            }
        } else {
            ForEach(0..<4, id: \.self) { _ in SkeletonGameCard().frame(width: side) }.skeleton()
        }
    }

    private func card(_ game: Game) -> some View {
        let title = GamePageText.title(game)
        return GameArtCard(game.manifest.images.first, title: title) { Text(verbatim: GamePageText.creatorName(game)) } top: {
            Spacer(minLength: 0)
            if game.id == chosen {
                Icon(.check, size: 18)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.onAction)
                    .frame(width: 32, height: 32)
                    .background(OnvoColor.action, in: Circle())
            }
        }
        .frame(width: side)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(tr("games.remix") + ", " + title)
    }
}
