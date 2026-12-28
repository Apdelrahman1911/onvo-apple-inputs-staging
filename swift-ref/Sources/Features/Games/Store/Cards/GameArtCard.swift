import SwiftUI

/// A game as nothing but its art. The picture melts into its own blurred colors, and the name and one quiet
/// line stand there. Every list of games is made of this.
struct GameArtCard<Line: View, Top: View>: View {
    private let art: String?
    private let title: String
    private let aspect: CGFloat
    private let isLarge: Bool
    private let line: Line
    private let top: Top

    /// - Parameters:
    ///   - aspect: width by height.
    ///   - line: one line below the name.
    ///   - top: what lies on the upper edge, such as the players.
    init(_ art: String?, title: String, aspect: CGFloat = GameCard.Size.small.aspect, isLarge: Bool = false,
         @ViewBuilder line: () -> Line, @ViewBuilder top: () -> Top) {
        self.art = art
        self.title = title
        self.aspect = aspect
        self.isLarge = isLarge
        self.line = line()
        self.top = top()
    }

    var body: some View {
        Color.clear
            .aspectRatio(aspect, contentMode: .fit)
            .overlay { MeltingArt(art, title: title, aspect: aspect, start: isLarge ? GameCard.Size.large.melt : GameCard.Size.small.melt) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: title)
                        .onvoFont(isLarge ? .title2 : .callout, weight: .semibold)
                        .lineLimit(isLarge ? 1 : 2)
                        .minimumScaleFactor(0.85)
                        .multilineTextAlignment(.leading)
                    line
                        .onvoFont(isLarge ? .meta : .caption)
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                }
                .padding(isLarge ? OnvoSpacing.lg : OnvoSpacing.md)
            }
            .overlay(alignment: .top) { HStack(spacing: OnvoSpacing.xs) { top }.padding(OnvoSpacing.sm) }
            .foregroundStyle(.white)
            .onvoCorners(OnvoRadius.xxl)
            .artEdge(OnvoRadius.xxl)
            // White words stand on dark colors in both themes.
            .environment(\.colorScheme, .dark)
            .contentShape(RoundedRectangle.onvo(OnvoRadius.xxl))
    }
}
