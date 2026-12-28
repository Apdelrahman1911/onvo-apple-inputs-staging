import SwiftUI

/// A wall of bricks at night.
struct NeonBackdrop: View {
    let canvas: ShareCanvas

    var body: some View {
        ZStack {
            Color.card(0x120E1C)
            Canvas { canvas, area in
                let brick = CGSize(width: 58, height: 22)
                var row = 0
                for y in stride(from: 0, through: area.height, by: brick.height) {
                    for x in stride(from: row.isMultiple(of: 2) ? 0 : -brick.width / 2, through: area.width, by: brick.width) {
                        let shade = Double((row * 7 + Int(x) * 3) % 5) * 0.012
                        canvas.fill(Path(roundedRect: CGRect(x: x + 1.2, y: y + 1.2, width: brick.width - 2.4, height: brick.height - 2.4), cornerRadius: 2.4), with: .color(.card(0x9A7FD1, 0.07 + shade)))
                    }
                    row += 1
                }
            }
            RadialGradient(colors: [.card(0xC1FB55, 0.2), .card(0xC1FB55, 0)], center: UnitPoint(x: 0.5, y: 0.5), startRadius: 0, endRadius: 260)
            RadialGradient(colors: [.card(0xFF3DBB, 0.3), .card(0xFF3DBB, 0)], center: UnitPoint(x: 0.5, y: 0.2), startRadius: 0, endRadius: 300)
            RadialGradient(colors: [.black.opacity(0), .black.opacity(0.62)], center: .center, startRadius: 170, endRadius: 440)
        }
    }
}

struct NeonCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark
    private let pink = Color.card(0xFF5CC8)

    var body: some View {
        CardFit { room in
            VStack(spacing: canvas == .story ? 30 : 14) {
                sign(room)
                if room != .tight { CardSign(data: data, ink: ink) }
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, canvas == .story ? canvas.margins.top - 24 : 14)
    }

    private func sign(_ room: CardRoom) -> some View {
        VStack(spacing: room == .ample ? 22 : 11) {
            face(room)
            if let asked = data.asked {
                Text(verbatim: asked).cardFont(.medium, 17).foregroundStyle(Color.card(0xFFD3F1)).multilineTextAlignment(.center).lineLimit(room == .ample ? 3 : 1).modifier(CardGlow(color: pink.opacity(0.8), size: 0.5))
            }
            CardWords(text: data.headline, color: .card(0xF4FFDC), sizes: room == .ample ? (46, 22) : (30, 16), lines: room == .ample ? 7 : 3, alignment: .center)
                .modifier(CardGlow(color: OnvoColor.lemon, size: 0.8))
            if let details = data.details { Text(verbatim: details).cardFont(.medium, 16).foregroundStyle(.white.opacity(0.84)).multilineTextAlignment(.center).lineLimit(2) }
            if let call = data.call, data.kind != .messageLink {
                Text(verbatim: call).cardFont(.semibold, 17).foregroundStyle(Color.card(0xFFE3F6)).lineLimit(1).minimumScaleFactor(0.7).modifier(CardGlow(color: pink, size: 0.6))
                    .padding(.horizontal, 24).frame(height: 46)
                    .overlay { Capsule().strokeBorder(Color.card(0xFFC4EC), lineWidth: 2.4).modifier(CardGlow(color: pink, size: 0.8)) }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, room == .ample ? 34 : 18)
        .frame(maxWidth: .infinity)
        .overlay { RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(Color.card(0xEBFFC0), lineWidth: 3).modifier(CardGlow(color: OnvoColor.lemon)) }
    }

    @ViewBuilder
    private func face(_ room: CardRoom) -> some View {
        let size: CGFloat = room == .ample ? 118 : room == .close ? 74 : 48
        if data.isGame, let art = data.art {
            CardFill(picture: art).frame(width: size * 1.7, height: size).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.card(0xFFC4EC), lineWidth: 2.4).modifier(CardGlow(color: pink, size: 0.8)) }
        } else {
            Group { if data.kind == .question { CardGuestAvatar(data: data, size: size) } else { CardAvatar(data: data, ink: ink, size: size) } }
                .padding(7).overlay { Circle().strokeBorder(Color.card(0xFFC4EC), lineWidth: 2.6).modifier(CardGlow(color: pink, size: 0.8)) }
        }
    }
}
