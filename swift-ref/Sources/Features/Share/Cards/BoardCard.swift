import SwiftUI

/// The board above a stadium. A few words are written in lamps, and long ones below it.
struct BoardCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark
    private static let step: CGFloat = 3.7

    private var isShort: Bool { data.headline.count <= 60 }

    var body: some View {
        CardFit { room in
            VStack(alignment: .leading, spacing: room == .ample ? 18 : 10) {
                board(room)
                VStack(alignment: .leading, spacing: 10) {
                    if let asked = data.asked { Text(verbatim: asked).cardFont(.medium, 17).foregroundStyle(ink.quiet).lineLimit(room == .ample ? 3 : 1) }
                    if !isShort { CardWords(text: data.headline, color: .white, sizes: room == .ample ? (32, 20) : (22, 15), weight: .medium, lines: room == .ample ? 9 : 4) }
                    if let details = data.details { Text(verbatim: details).cardFont(.regular, 18).foregroundStyle(ink.quiet).lineLimit(2) }
                }
                if let scene = data.scene, room == .ample { CardArt(picture: scene, ratio: data.isGame || data.asked == nil && isShort ? 16 / 9 : 2.2, radius: 18) }
                HStack(spacing: 12) {
                    if let call = data.call, data.kind != .messageLink { CardCall(text: call, ink: ink) } else if !data.isGame { CardByline(data: data, ink: ink) }
                    Spacer(minLength: 0)
                    CardLogo(color: .white, height: 24)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, canvas == .story ? canvas.margins.top - 10 : 18)
    }

    private func board(_ room: CardRoom) -> some View {
        let text = (isShort ? data.headline : data.speakerName).uppercased()
        return lamps(text, OnvoColor.lemon, room)
            .padding(.horizontal, 16)
            .padding(.vertical, room == .ample ? 20 : 14)
            .frame(maxWidth: .infinity, minHeight: room == .ample ? 156 : room == .close ? 100 : 74, alignment: .leading)
            .background {
                CardDots(color: .white.opacity(0.085), step: Self.step) { _ in 0.66 }.background(Color.card(0x0B0D08))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.card(0x34382C), lineWidth: 5) }
            .shadow(color: OnvoColor.lemon.opacity(0.28), radius: 30)
    }

    private func lamps(_ text: String, _ color: Color, _ room: CardRoom) -> some View {
        let size = CardWords.size(of: text, room == .ample ? (56, 36) : (44, 30))
        let words = Text(verbatim: text).cardFont(.extrabold, size).tracking(size * 0.02).lineSpacing(2).multilineTextAlignment(.leading).lineLimit(room == .ample ? 5 : 2).minimumScaleFactor(0.6)
        return words.foregroundStyle(.clear)
            .overlay { CardDots(color: color, step: Self.step) { _ in 0.76 }.mask(alignment: .leading) { words } }
    }
}

struct BoardBackdrop: View {
    var body: some View {
        ZStack {
            Color.card(0x050604)
            RadialGradient(colors: [.card(0xC1FB55, 0.26), .card(0xC1FB55, 0)], center: UnitPoint(x: 0.5, y: 0), startRadius: 0, endRadius: 420)
        }
    }
}
