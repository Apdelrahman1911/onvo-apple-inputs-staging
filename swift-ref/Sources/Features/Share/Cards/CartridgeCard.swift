import SwiftUI

/// A cartridge one could push into a console.
struct CartridgeBackdrop: View {
    var body: some View {
        ZStack {
            OnvoColor.lemon
            // Rays from the middle.
            Canvas { canvas, area in
                let middle = CGPoint(x: area.width / 2, y: area.height * 0.44), far = area.height
                var path = Path()
                for ray in stride(from: 0, to: 28, by: 2) {
                    let (one, two) = (CGFloat(ray) / 14 * .pi, CGFloat(ray + 1) / 14 * .pi)
                    path.move(to: middle)
                    path.addLine(to: CGPoint(x: middle.x + cos(one) * far, y: middle.y + sin(one) * far))
                    path.addLine(to: CGPoint(x: middle.x + cos(two) * far, y: middle.y + sin(two) * far))
                    path.closeSubpath()
                }
                canvas.fill(path, with: .color(.card(0xB2EF45)))
            }
        }
    }
}

struct CartridgeCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onLemon

    var body: some View {
        CardFit { room in
            VStack(spacing: canvas == .story ? 30 : 12) {
                cartridge(room)
                if room != .tight {
                    HStack(spacing: 14) {
                        if let call = data.call, data.kind != .messageLink { CardCall(text: call, ink: ink) } else { CardLogo(color: ink.text, height: 28) }
                        Text(verbatim: data.address).cardFont(.semibold, 15).foregroundStyle(ink.text).lineLimit(1)
                    }
                }
            }
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 20 : 12)
    }

    private func cartridge(_ room: CardRoom) -> some View {
        VStack(spacing: room == .ample ? 16 : 8) {
            // The grip.
            HStack(spacing: 7) {
                grooves
                CardLogo(color: .white.opacity(0.34), height: 26).frame(width: 112, height: 24).background(.black.opacity(0.3), in: Capsule())
                grooves
            }
            .frame(height: 24)
            label(room)
            if room == .ample {
                Triangle().fill(.black.opacity(0.34)).frame(width: 30, height: 18)
                    .overlay(alignment: .bottom) { Triangle().stroke(.white.opacity(0.1), lineWidth: 1) }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, room == .ample ? 18 : 16)
        .frame(width: 302)
        .background {
            CartridgeShape().fill(LinearGradient(colors: [.card(0x3A3D36), .card(0x22241F), .card(0x191B17)], startPoint: .top, endPoint: .bottom))
                .overlay { CartridgeShape().stroke(.white.opacity(0.16), lineWidth: 1.2) }
        }
        .shadow(color: .card(0x2A4400, 0.5), radius: 30, y: 22)
    }

    private var grooves: some View {
        VStack(spacing: 4) { ForEach(0..<4, id: \.self) { _ in Capsule().fill(.black.opacity(0.42)).frame(height: 2.6) } }
    }

    private func label(_ room: CardRoom) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let scene = data.scene {
                CardFill(picture: scene).frame(height: room == .ample ? 214 : room == .close ? 116 : 70)
            }
            VStack(alignment: .leading, spacing: 6) {
                if let asked = data.asked { Text(verbatim: asked).cardFont(.medium, 14).foregroundStyle(Color.card(0x5C6356)).lineLimit(room == .ample ? 2 : 1) }
                CardWords(text: data.headline, color: OnvoColor.onAction, sizes: sizes(room), weight: .extrabold, lines: room == .ample ? 8 : 3)
                HStack(spacing: 6) {
                    if let details = data.isGame ? data.details : data.handle { Text(verbatim: details).cardFont(.semibold, 14).foregroundStyle(Color.card(0x5C6356)).lineLimit(1) }
                    Spacer(minLength: 0)
                    CardMark(color: OnvoColor.onAction, width: 26)
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card(0xF7F8F2))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .top) {
            LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0)], startPoint: .topLeading, endPoint: .center).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func sizes(_ room: CardRoom) -> (few: CGFloat, many: CGFloat) { room == .ample ? (36, 17) : (24, 14) }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: rect.minX, y: rect.minY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.minY)); $0.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)); $0.closeSubpath() }
    }
}

/// Round on top, with a step at both sides near the end, where it goes in.
private struct CartridgeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let step: CGFloat = 12, low: CGFloat = 40
        let top = UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: 26, style: .continuous)
            .path(in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - low))
        let end = UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10, style: .continuous)
            .path(in: CGRect(x: rect.minX + step, y: rect.maxY - low - 8, width: rect.width - step * 2, height: low + 8))
        return top.union(end)
    }
}
