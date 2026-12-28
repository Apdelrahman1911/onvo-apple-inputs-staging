import SwiftUI

/// Dots, thick lines and somebody who says it out loud.
struct ComicBackdrop: View {
    var body: some View {
        ZStack {
            Color.card(0x4DA8FF)
            CardDots(color: .card(0x2B7FE0), step: 13) { place in max(0, 0.95 - place.y * 1.15) }
            CardDots(color: .card(0xFFE14D), step: 13) { place in max(0, place.y * 1.7 - 0.92) }
        }
    }
}

struct ComicCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let line = Color.card(0x0E1208)

    var body: some View {
        CardFit { room in
            VStack(spacing: room == .ample ? 6 : 2) {
                bubble(room)
                panel(room)
                CardSign(data: data, ink: CardInk.onLight).padding(.horizontal, 14).frame(height: 40).background(.white, in: Capsule())
                    .overlay { Capsule().strokeBorder(line, lineWidth: 3) }
                    .padding(.top, room == .ample ? 18 : 8)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, canvas == .story ? canvas.margins.top - 18 : 12)
    }

    private func bubble(_ room: CardRoom) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let asked = data.asked { Text(verbatim: asked).cardFont(.semibold, 15).foregroundStyle(line.opacity(0.62)).lineLimit(room == .ample ? 3 : 1) }
            CardWords(text: data.headline, color: line, sizes: room == .ample ? (42, 19) : (28, 15), weight: .extrabold, lines: room == .ample ? 8 : 3)
            if let details = data.details { Text(verbatim: details).cardFont(.semibold, 15).foregroundStyle(line.opacity(0.7)).lineLimit(2) }
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ComicBubble().fill(.white) }
        .background { ComicBubble().fill(line).offset(x: 6, y: 7) }
        .overlay { ComicBubble().stroke(line, lineWidth: 5) }
        .zIndex(1)
    }

    private func panel(_ room: CardRoom) -> some View {
        let height: CGFloat = room == .ample ? 238 : room == .close ? 118 : 70
        return Group {
            if let scene = data.scene ?? data.speaker { CardFill(picture: scene).saturation(1.4).contrast(1.15) } else { OnvoColor.lemon.overlay { CardMark(color: line, width: 110) } }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .overlay { CardDots(color: .black.opacity(0.2), step: 7) { place in max(0, place.y * 0.9 - 0.28) } }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(line).offset(x: 6, y: 7) }
        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(line, lineWidth: 5) }
        .rotationEffect(.degrees(-1.6))
        .overlay(alignment: .bottomTrailing) {
            if let call = data.call, data.kind != .messageLink, room != .tight {
                Text(verbatim: call).cardFont(.extrabold, 17).foregroundStyle(line).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.6)
                    .frame(width: 86).frame(width: 138, height: 138)
                    .background { CardBurst(points: 13, depth: 0.76).fill(OnvoColor.lemon) }
                    .overlay { CardBurst(points: 13, depth: 0.76).stroke(line, style: StrokeStyle(lineWidth: 4.5, lineJoin: .round)) }
                    .rotationEffect(.degrees(9)).scaleEffect(room == .ample ? 1 : 0.7, anchor: .bottomTrailing).offset(x: 12, y: 30)
            }
        }
    }
}

/// A bubble whose tail points at the panel below.
private struct ComicBubble: Shape {
    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - 24)
        let tail = Path {
            $0.move(to: CGPoint(x: rect.minX + 52, y: body.maxY - 6)); $0.addLine(to: CGPoint(x: rect.minX + 44, y: rect.maxY))
            $0.addLine(to: CGPoint(x: rect.minX + 92, y: body.maxY - 6)); $0.closeSubpath()
        }
        return RoundedRectangle(cornerRadius: 28, style: .continuous).path(in: body).union(tail)
    }
}
