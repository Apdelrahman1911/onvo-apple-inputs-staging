import SwiftUI

/// An old screen in a dark hall, a little out of tune.
struct ArcadeBackdrop: View {
    var body: some View {
        ZStack {
            Color.card(0x07060D)
            RadialGradient(colors: [.card(0x4B2BFF, 0.55), .card(0x4B2BFF, 0)], center: UnitPoint(x: 0.1, y: 0.02), startRadius: 0, endRadius: 330)
            RadialGradient(colors: [.card(0xFF2E88, 0.42), .card(0xFF2E88, 0)], center: UnitPoint(x: 1, y: 1), startRadius: 0, endRadius: 340)
        }
    }
}

struct ArcadeCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk(text: .white, quiet: .card(0x9FF7E3), accent: OnvoColor.lemon, onAccent: OnvoColor.onAction, fill: .white.opacity(0.12))

    var body: some View {
        CardFit { room in
            VStack(alignment: .leading, spacing: room == .ample ? 16 : 9) {
                HStack(spacing: 5) {
                    Text(verbatim: data.handle ?? "1UP").cardFont(.extrabold, 15).foregroundStyle(OnvoColor.lemon).lineLimit(1)
                    Spacer()
                    ForEach(0..<3, id: \.self) { _ in PixelHeart().fill(Color.card(0xFF3D6E)).frame(width: 17, height: 15) }
                }
                if let scene = data.scene, room != .tight {
                    CardFill(picture: scene).frame(height: room == .ample ? 246 : 120).saturation(1.35).contrast(1.12)
                        .overlay { CardScanlines() }
                        .overlay { Rectangle().strokeBorder(OnvoColor.lemon, lineWidth: 3) }
                } else if room == .ample {
                    CardMark(color: OnvoColor.lemon, width: 150).frame(maxWidth: .infinity).padding(.vertical, 18)
                }
                if let asked = data.asked { Text(verbatim: "› " + asked).cardFont(.medium, 16).foregroundStyle(ink.quiet).lineLimit(room == .ample ? 3 : 1) }
                split(data.headline, room)
                if let details = data.details { Text(verbatim: details).cardFont(.medium, 16).foregroundStyle(ink.quiet).lineLimit(2) }
                Spacer(minLength: 0)
                HStack {
                    if let call = data.call, data.kind != .messageLink {
                        Text(verbatim: "▶ " + call.uppercased()).cardFont(.extrabold, 16).foregroundStyle(OnvoColor.lemon).lineLimit(1).minimumScaleFactor(0.7)
                    } else { CardNameLine(data: data, ink: ink) }
                    Spacer(minLength: 8)
                    CardLogo(color: .white, height: 22)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { RadialGradient(colors: [.card(0x1D2250), .card(0x0A0A1C)], center: .center, startRadius: 10, endRadius: 380) }
            .overlay { CardScanlines(color: .black.opacity(0.2)) }
            .overlay { RadialGradient(colors: [.black.opacity(0), .black.opacity(0.5)], center: .center, startRadius: 180, endRadius: 400) }
            .clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 38, style: .continuous).strokeBorder(Color.card(0x2A2C44), lineWidth: 7) }
            .overlay { RoundedRectangle(cornerRadius: 38, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, canvas == .story ? canvas.margins.top - 12 : 14)
    }

    /// Red, blue and white that do not quite meet.
    private func split(_ text: String, _ room: CardRoom) -> some View {
        let sizes: (few: CGFloat, many: CGFloat) = room == .ample ? (44, 20) : (30, 16), lines = room == .ample ? 7 : 3
        func words(_ color: Color) -> some View { CardWords(text: text, color: color, sizes: sizes, weight: .extrabold, lines: lines) }
        return ZStack(alignment: .topLeading) {
            words(.card(0xFF2E63, 0.9)).offset(x: -2.4)
            words(.card(0x12E2FF, 0.9)).offset(x: 2.4)
            words(.white)
        }
    }
}

/// A heart out of nine by eight squares.
private struct PixelHeart: Shape {
    private static let rows = [".XX...XX.", "XXXX.XXXX", "XXXXXXXXX", "XXXXXXXXX", ".XXXXXXX.", "..XXXXX..", "...XXX...", "....X...."]

    func path(in rect: CGRect) -> Path {
        let width = rect.width / 9, height = rect.height / 8
        return Path { path in
            for (y, row) in Self.rows.enumerated() {
                for (x, mark) in row.enumerated() where mark == "X" {
                    path.addRect(CGRect(x: rect.minX + CGFloat(x) * width, y: rect.minY + CGFloat(y) * height, width: width + 0.2, height: height + 0.2))
                }
            }
        }
    }
}
