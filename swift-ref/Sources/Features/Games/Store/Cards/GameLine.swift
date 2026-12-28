import SwiftUI

/// A game in any list, picker or ranking: its wide art, its name, and one quiet line. Everything else
/// about it is on its page, so a list stays calm.
struct GameLine: View {
    static let art: CGFloat = 112

    let game: Game
    var note: String?
    /// Lets the page of the game grow out of the art.
    var source: String?
    /// Only where the row starts the game does the player grow out of it.
    var startsGame = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 14) {
            art
            VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
                Text(verbatim: GamePageText.title(game))
                    .onvoFont(.headline)
                    .foregroundStyle(OnvoColor.text)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                Text(verbatim: note ?? Self.facts(game))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    /// "Racing · 1–4 players"
    @MainActor static func facts(_ game: Game) -> String { [tr(game.category.titleKey), GamePageText.players(game)].joined(separator: " · ") }

    @ViewBuilder
    private var art: some View {
        let art = CoverImage(game.cover, title: GamePageText.title(game), radius: OnvoRadius.lg).frame(width: Self.art)
        if let source {
            if startsGame {
                art.coverSource(source, radius: OnvoRadius.lg).playerOrigin(game.id)
            } else {
                art.coverSource(source, radius: OnvoRadius.lg)
            }
        } else { art }
    }
}

/// The same while the games load.
struct SkeletonGameRow: View {
    var body: some View {
        HStack(spacing: 14) {
            SkeletonBox(radius: OnvoRadius.lg).aspectRatio(CoverRatio.wide.value, contentMode: .fit).frame(width: GameLine.art)
            VStack(alignment: .leading, spacing: 10) {
                SkeletonLine(width: 130)
                SkeletonLine(width: 90, height: 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, OnvoSpacing.page)
    }
}
