import SwiftUI

/// Every picture after the cover. A tap opens the viewer there.
struct GameScreenshots: View {
    let game: Game
    let pictures: Namespace.ID
    let open: (MediaItem.ID) -> Void

    static func items(of game: Game) -> [MediaItem] {
        MediaItem.list(game.images) { GamePageText.screenshot($0, of: game) }
    }

    var body: some View {
        let items = Self.items(of: game).dropFirst()
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SectionHeader(tr("games.page.screenshots"))
                    .accessibilityValue(tr("games.page.screenshotCount", count: items.count))
                    .padding(.horizontal, OnvoSpacing.page)
                strip(Array(items))
            }
        }
    }

    private func strip(_ items: [MediaItem]) -> some View {
        let size = CGSize(width: 272, height: 153)
        return ScrollView(.horizontal) {
            LazyHStack(spacing: OnvoSpacing.md) {
                ForEach(items) { item in
                    Button { open(item.id) } label: {
                        CoverImage(item.address, title: game.title).frame(width: size.width)
                    }
                    .buttonStyle(.pressable)
                    .mediaViewerSource(item.id, in: pictures)
                    .accessibilityLabel(item.label ?? "")
                }
            }
            .scrollTargetLayout()
        }
        .frame(height: size.height)
        .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}
