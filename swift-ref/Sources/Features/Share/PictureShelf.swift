import SwiftUI

/// Where a picture was tapped, and in which look.
struct PictureStop: Hashable {
    let spot: PictureSpot
    let design: ShareDesign
}

/// The piece as a picture for every app that takes one, each in its own shape and in another look.
struct PictureShelf: View {
    let card: ShareCardModel
    let open: (PictureStop) -> Void
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership

    private static let height: CGFloat = 188

    private var offers: [PictureSpot: ShareDesign] {
        ShareDesign.offers(for: card.item.kind, hasArt: card.item.art != nil, hasPlus: membership.hasPlus || app.status?.user.plusActive == true)
    }

    var body: some View {
        let offers = offers
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("share.pictures"), subtitle: tr("share.pictures.text")).padding(.horizontal, OnvoSpacing.page)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: OnvoSpacing.md) {
                    ForEach(PictureSpot.allCases) { spot in
                        if let design = offers[spot] { tile(PictureStop(spot: spot, design: design)) }
                    }
                }
            }
            .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
        }
        .task(id: card.isReady ? card.item.id : nil) {
            for (spot, design) in offers {
                card.drawSmall(design, on: spot.canvas)
                await Task.yield()
            }
        }
    }

    private func tile(_ stop: PictureStop) -> some View {
        Button { open(stop) } label: {
            VStack(spacing: OnvoSpacing.sm) {
                PictureThumb(card: card, design: stop.design, canvas: stop.spot.canvas, radius: OnvoRadius.xl)
                    .frame(width: Self.height * stop.spot.canvas.ratio, height: Self.height)
                    .overlay(alignment: .bottomTrailing) { SocialMark(stop.spot.brand, size: 26, onDisc: true).padding(7) }
                // The app and the place in it. "Story" alone could be one of ONVO.
                Text(verbatim: stop.spot.title)
                    .onvoLabelFont(.caption, weight: .medium)
                    .foregroundStyle(OnvoColor.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(width: Self.height * stop.spot.canvas.ratio)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stop.spot.title)
        .accessibilityHint(tr("share.pictures"))
        .accessibilityAddTraits(.isButton)
    }
}

/// A small copy of one look.
struct PictureThumb: View {
    let card: ShareCardModel
    let design: ShareDesign
    let canvas: ShareCanvas
    var radius: CGFloat = OnvoRadius.md

    var body: some View {
        Group {
            if let picture = card.small[canvas]?[design] {
                Image(uiImage: picture).resizable().interpolation(.high).scaledToFit().transition(.opacity)
            } else {
                SkeletonBox(radius: radius).skeleton()
            }
        }
        .aspectRatio(canvas.ratio, contentMode: .fit)
        .onvoCorners(radius)
        .artEdge(radius)
        .onvoAnimation(OnvoMotion.fade, value: card.small[canvas]?[design] == nil)
    }
}

extension PictureSpot {
    var brand: LinkType {
        switch self {
        case .instagramStory, .instagramPost: .ig
        case .snapchat: .sn
        case .x: .tw
        case .whatsAppStatus: .wa
        }
    }

    @MainActor var title: String { tr("share.spot.\(rawValue)") }
}
