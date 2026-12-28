import SwiftUI

/// The warmth around a person, as on the photo of an aura.
struct AuraBackdrop: View {
    let canvas: ShareCanvas

    var body: some View {
        let far = canvas.size.height * 0.9, middle = UnitPoint(x: 0.5, y: canvas == .story ? 0.31 : 0.3)
        ZStack {
            Color.card(0x12062E)
            RadialGradient(stops: [.init(color: .card(0xFBFFC2), location: 0), .init(color: .card(0xC1FB55), location: 0.11), .init(color: .card(0xFF9A2E), location: 0.24),
                                   .init(color: .card(0xF23A63), location: 0.4), .init(color: .card(0x8A2BE2), location: 0.64), .init(color: .card(0x12062E), location: 1)],
                           center: middle, startRadius: 0, endRadius: far)
            RadialGradient(colors: [.card(0x2F6BFF, 0.75), .card(0x2F6BFF, 0)], center: UnitPoint(x: 0.02, y: 0.78), startRadius: 0, endRadius: far * 0.42)
            RadialGradient(colors: [.card(0xFF7AD9, 0.6), .card(0xFF7AD9, 0)], center: UnitPoint(x: 1, y: 0.62), startRadius: 0, endRadius: far * 0.36)
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.36)], startPoint: .center, endPoint: .bottom)
            CardGrain(strength: 0.3)
        }
    }
}

struct AuraCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk(text: .white, quiet: .white.opacity(0.82), accent: .white, onAccent: .card(0x2A0E4A), fill: .white.opacity(0.18))

    var body: some View {
        CardFit { room in
            VStack(spacing: 0) {
                core(room)
                Spacer(minLength: room == .ample ? 24 : 12)
                VStack(spacing: room == .ample ? 14 : 9) {
                    if let asked = data.asked { Text(verbatim: asked).cardFont(.medium, 17).foregroundStyle(ink.quiet).lineLimit(room == .ample ? 3 : 1) }
                    CardWords(text: data.headline, color: ink.text, sizes: room == .ample ? (46, 21) : (32, 16), lines: room == .ample ? 7 : 3, alignment: .center)
                    if let details = data.details { Text(verbatim: details).cardFont(.regular, 17).lineSpacing(3).foregroundStyle(ink.quiet).lineLimit(2) }
                    if let call = data.call, data.kind != .messageLink { CardCall(text: call, ink: ink).padding(.top, 4) }
                }
                .multilineTextAlignment(.center)
                .shadow(color: .card(0x3A0A2E, 0.4), radius: 9)
                Spacer(minLength: 14)
                CardSign(data: data, ink: ink)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 28)
        .padding(.top, canvas == .story ? 104 : 24)
        .padding(.bottom, canvas.margins.bottom)
    }

    @ViewBuilder
    private func core(_ room: CardRoom) -> some View {
        let size: CGFloat = room == .ample ? 176 : room == .close ? 104 : 64
        if data.isGame, let art = data.art {
            CardFill(picture: art).frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
                .shadow(color: .card(0xFF4D6D, 0.7), radius: 34)
        } else {
            Group {
                if data.kind == .question { CardGuestAvatar(data: data, size: size) } else { CardAvatar(data: data, ink: ink, size: size) }
            }
            .shadow(color: .card(0xFF4D6D, 0.7), radius: 34)
        }
    }
}
