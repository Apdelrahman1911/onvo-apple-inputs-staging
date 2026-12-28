import SwiftUI

/// The art of a game from the top edge of the screen down behind its name, where it dissolves
/// into its own blurred colors. Pulling the page down stretches and softens it.
struct GameArtHeader: View {
    let game: Game
    let width: CGFloat
    /// Status bar and navigation bar.
    let topInset: CGFloat
    let open: () -> Void

    /// How far the name reaches up into the art.
    static let overlap: CGFloat = 104

    /// Nearly square on a phone. On an iPad that would leave no room for the page.
    static func height(width: CGFloat, topInset: CGFloat) -> CGFloat {
        max(min(width * 0.92, 460), topInset + overlap + 90)
    }

    var body: some View {
        let height = Self.height(width: width, topInset: topInset)
        Button(action: open) {
            art(height)
                .fillsPull(softens: true)
        }
        .buttonStyle(.plain)
        .disabled(game.images.isEmpty)
        .accessibilityLabel(game.images.isEmpty ? GamePageText.title(game) : GamePageText.screenshot(0, of: game))
    }

    private func art(_ height: CGFloat) -> some View {
        // Covers are wide, so the picture is decoded for the width it has at this height.
        RemoteImage(game.cover, targetSize: CGSize(width: max(width, height * 16 / 9), height: height)) {
            CoverPlaceholder(title: game.title, showsInitial: $0 == .missing)
        }
        .playerOrigin(game.id)
        .frame(height: height)
        .overlay(alignment: .top) { OnvoGradient.artUnderBar.frame(height: topInset + 28) }
        .mask { LinearGradient(stops: Self.fade, startPoint: .top, endPoint: .bottom) }
        .contentShape(Rectangle())
    }

    /// Mostly gone where the name begins, so the name is readable on any art and in both themes.
    private static let fade: [Gradient.Stop] = [
        .init(color: .black, location: 0),
        .init(color: .black, location: 0.42),
        .init(color: .black.opacity(0.62), location: 0.6),
        .init(color: .black.opacity(0.2), location: 0.76),
        .init(color: .clear, location: 0.96),
    ]
}
