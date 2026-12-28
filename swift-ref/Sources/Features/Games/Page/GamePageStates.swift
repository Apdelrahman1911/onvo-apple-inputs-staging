import SwiftUI

/// The page before there is a game to show: loading, not there, or not reachable.
struct GamePagePlaceholder: View {
    let phase: GamePageModel.Phase
    let isLink: Bool
    let width: CGFloat
    let topInset: CGFloat
    let retry: () -> Void

    var body: some View {
        switch phase {
        case .loading, .ready: skeleton
        case .gone:
            GameGoneNote(isLink: isLink).padding(OnvoSpacing.page).padding(.top, topInset + 60).readableWidth()
        case .failed(let error):
            Group {
                if error.httpStatus >= 500 {
                    EmptyState(art: .broken, title: tr("games.unavailable.service")) {
                        OnvoButton(tr("games.error.retry"), icon: .refresh, kind: .secondary, action: retry)
                    }
                } else {
                    // It also loads by itself when the connection is back.
                    ErrorState(error, retry: retry)
                }
            }
            .padding(.top, topInset + 40)
        }
    }

    private var skeleton: some View {
        VStack(spacing: 0) {
            SkeletonBox(radius: 0).frame(height: GameArtHeader.height(width: width, topInset: topInset))
            VStack(spacing: OnvoSpacing.xl) {
                SkeletonLine(width: 210, height: 30)
                HStack(spacing: OnvoSpacing.sm) {
                    SkeletonCircle(size: 28)
                    SkeletonLine(width: 110)
                }
                SkeletonBox(radius: 26).frame(height: 52)
                SkeletonText(lines: 3)
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.top, OnvoSpacing.lg)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .skeleton()
    }
}

/// Stands in the place of the buttons of a game that can not be played any more.
struct GameGoneNote: View {
    let isLink: Bool
    @Environment(AppRouter.self) private var router

    var body: some View {
        Card(padding: 20) {
            Icon(isLink ? .link : .games, size: 26).foregroundStyle(OnvoColor.textSecondary)
            VStack(alignment: .leading, spacing: 6) {
                Text(tr(isLink ? "games.link.gone" : "games.unavailable.title"))
                    .onvoFont(.title2)
                    .foregroundStyle(OnvoColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text(tr(isLink ? "games.link.gone.body" : "games.unavailable.body"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            OnvoButton(tr("games.library.browse"), kind: .secondary) { router.open(AppLink.store(category: nil)) }
        }
    }
}
