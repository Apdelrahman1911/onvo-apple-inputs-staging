import SwiftUI

/// The front page. The name of ONVO is as wide as the paper, and the picture is all of it.
struct MagazineBackdrop: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            if let picture = data.scene {
                CardFill(picture: picture)
                LinearGradient(stops: [.init(color: .black.opacity(0.36), location: 0), .init(color: .black.opacity(0), location: 0.34),
                                       .init(color: .black.opacity(0.1), location: 0.5), .init(color: .black.opacity(0.74), location: 1)], startPoint: .top, endPoint: .bottom)
            } else {
                Color.card(0xFF5A36)
                CardDots(color: .card(0xFF7A55), step: 13) { place in max(0, 0.9 - place.y * 1.5) }
            }
        }
    }
}

struct MagazineCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark

    var body: some View {
        CardFit { room in
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(verbatim: Date.now.formatted(.dateTime.month(.wide).year().locale(AppLocale.current.format())))
                    Spacer()
                    Text(verbatim: data.address)
                }
                .font(OnvoFont.font(.semibold, size: 12)).foregroundStyle(.white).lineLimit(1)
                CardLogo(color: OnvoColor.lemon, height: canvas == .square ? 74 : 164).frame(maxWidth: .infinity).frame(height: canvas == .square ? 58 : 104)
                Spacer(minLength: 10)
                VStack(alignment: .leading, spacing: room == .ample ? 12 : 8) {
                    if let asked = data.asked {
                        Text(verbatim: asked).cardFont(.semibold, 15).foregroundStyle(OnvoColor.onAction).lineLimit(room == .ample ? 3 : 1)
                            .padding(.horizontal, 10).padding(.vertical, 6).background(OnvoColor.lemon)
                    }
                    CardWords(text: data.headline, color: .white, sizes: room == .ample ? (56, 20) : (36, 16), weight: .extrabold, lines: room == .ample ? 8 : 4)
                    HStack(alignment: .bottom, spacing: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            if let details = data.details { Text(verbatim: details).cardFont(.medium, 16).lineSpacing(2).foregroundStyle(.white).lineLimit(room == .ample ? 3 : 1) }
                            if data.kind == .profile, let handle = data.handle { Text(verbatim: handle).cardFont(.semibold, 15).foregroundStyle(OnvoColor.lemon) }
                            if !data.isGame, data.kind != .profile { CardNameLine(data: data, ink: ink) }
                            if let call = data.call, data.kind != .messageLink { Text(verbatim: call).cardFont(.semibold, 15).foregroundStyle(OnvoColor.lemon) }
                        }
                        Spacer(minLength: 0)
                        if room != .tight {
                            CardBarcode(text: data.address, color: .black).frame(width: 74, height: 34).padding(7).background(.white)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, canvas == .story ? 62 : 18)
        .padding(.bottom, canvas == .story ? canvas.margins.bottom : 20)
    }
}
