import SwiftUI

/// Places on the page are measured from its top edge, below the toolbar.
enum ProfileSpace {
    static let page = "profile"
}

/// The art behind the toolbar and the face, which dissolves into the colors of the stage.
struct ProfileBandView: View {
    let band: ProfileBand
    let width: CGFloat
    /// The part under the status bar and the toolbar.
    let topInset: CGFloat
    let onGame: (String) -> Void

    private var height: CGFloat { ProfileBand.height(width: width) + topInset }

    var body: some View {
        ZStack {
            if let address = band.address {
                RemoteImage(address) { _ in Color.clear }
                    .id(address)
                    .transition(.opacity)
            }
        }
        .onvoAnimation(OnvoMotion.fade, value: band.address)
        .frame(width: width, height: height)
        .clipped()
        .overlay(alignment: .top) { OnvoGradient.artUnderBar.frame(height: topInset + 28) }
        .mask { LinearGradient(stops: Self.fade, startPoint: .top, endPoint: .bottom) }
        .accessibilityHidden(true)
        .overlay { gameLink }
    }

    private static let fade: [Gradient.Stop] = [
        .init(color: .black, location: 0),
        .init(color: .black, location: 0.4),
        .init(color: .black.opacity(0.5), location: 0.7),
        .init(color: .clear, location: 1),
    ]

    /// The art of a game leads to it. The name would push the page out of balance, so it is only spoken.
    @ViewBuilder
    private var gameLink: some View {
        if case .game(let id, let title, _) = band {
            Button { onGame(id) } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .coverSource("profile/\(id)", radius: 0)
                .padding(.top, topInset)
                .accessibilityLabel(title)
        }
    }
}

/// What the whole header stands on, from the top edge of the screen to below the buttons: the colors of the art,
/// blurred until nothing else is left, or the plain shade of a card. It stretches when the page is pulled down.
struct ProfileStage: View {
    let band: ProfileBand
    let width: CGFloat
    let topInset: CGFloat
    /// The page lies over the lower edge with round corners of its own, so this one stays straight.
    let isCovered: Bool
    let onGame: (String) -> Void

    @Environment(\.accessibilityReduceTransparency) private var isPlain

    private var address: String? { band.address }

    var body: some View {
        ZStack(alignment: .top) {
            OnvoColor.card
            if !isPlain, let address { ArtColors(address: address).id(address).transition(.opacity) }
            if band != .none { ProfileBandView(band: band, width: width, topInset: topInset, onGame: onGame) }
        }
        .onvoAnimation(OnvoMotion.fade, value: address)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: isCovered ? 0 : PageEdge.radius,
                                          bottomTrailingRadius: isCovered ? 0 : PageEdge.radius, style: .continuous))
        .fillsPull()
    }
}

extension ProfileBand {
    var address: String? {
        switch self {
        case .none: nil
        case .game(_, _, let image): image
        case .picture(let image): image
        }
    }
}
