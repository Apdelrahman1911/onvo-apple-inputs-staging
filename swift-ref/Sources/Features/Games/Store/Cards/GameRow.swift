import SwiftUI

/// A game in a list, with a button that starts it. In a ranking it carries its place and score instead.
struct GameRow: View {
    let game: Game
    let section: String
    var rank: Int?
    private var taps = GameTaps()
    @Environment(\.dynamicTypeSize) private var typeSize

    init(game: Game, section: String, rank: Int? = nil) {
        self.game = game
        self.section = section
        self.rank = rank
    }

    private var source: String { "\(section)/\(game.id)" }

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            Button { taps.open(game, from: source) } label: {
                HStack(spacing: OnvoSpacing.md) {
                    if let rank {
                        Text(verbatim: "\(rank)")
                            .onvoFont(.title, weight: .bold)
                            .monospacedDigit()
                            .foregroundStyle(rank <= 3 ? OnvoColor.text : OnvoColor.textTertiary)
                            .frame(minWidth: 22)
                    }
                    GameLine(game: game, note: rank == nil ? nil : GamePageText.creatorName(game), source: source, startsGame: rank == nil)
                }
            }
            .buttonStyle(.pressable)
            if typeSize.isAccessibilitySize {
                EmptyView()
            } else if rank == nil {
                OnvoButton(tr("games.play.short"), kind: .secondary, size: .small) { taps.play(game) }.fixedSize()
            } else {
                Button { taps.open(game, from: source, focus: .ratings) } label: {
                    GameScore(game: game).fixedSize().touchHeight(from: 22)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, rank == nil ? OnvoSpacing.sm : 0)
        .contentShape(.contextMenuPreview, RoundedRectangle.onvo(OnvoRadius.lg))
        .gameMenu(game)
        .gameVoice(game, source: source, prefix: rank.map { tr("games.topRated.rank", ["rank": $0]) })
    }
}

#if DEBUG
#Preview("Rows") {
    ScrollView {
        VStack {
            ForEach(GameSamples.games) { GameRow(game: $0, section: "preview") }
            ForEach(Array(GameSamples.games.prefix(3).enumerated()), id: \.offset) { GameRow(game: $1, section: "ranked", rank: $0 + 1) }
        }
        .padding()
    }
    .gamePreviewSetting()
}
#endif
