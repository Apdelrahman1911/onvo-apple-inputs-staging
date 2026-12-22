import SwiftUI

/// Frost (Plus) — a pale icy sky scattered with crystalline glass facets. Clean
/// dark type laid straight on the frost (no boxed card); cool and minimal.
struct FrostCard: View {
    let data: ShareCardData

    private let ink = Color(red: 0.12, green: 0.16, blue: 0.24)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.88, green: 0.93, blue: 0.99),
                                    Color(red: 0.93, green: 0.96, blue: 0.99),
                                    Color(red: 0.83, green: 0.91, blue: 0.97)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            facets

            VStack(alignment: .leading, spacing: 0) {
                CardChrome.logo(ink)
                Spacer(minLength: 0)
                Capsule().fill(Color(red: 0.35, green: 0.60, blue: 0.85))
                    .frame(width: 46, height: 4).padding(.bottom, 18)
                if data.kind == .post {
                    QAConnectorBlock(data: data, palette: frostPalette)
                } else {
                    ProfileIdentityBlock(data: data, palette: frostPalette)
                }
                Spacer(minLength: 0)
                CardChrome.footer(data, ink.opacity(0.55))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 44).padding(.horizontal, 32)
        }
    }

    private var frostPalette: CardPalette {
        CardPalette(primaryText: ink, secondaryText: ink.opacity(0.55),
                    chipBackground: .white.opacity(0.7),
                    accent: Color(red: 0.30, green: 0.55, blue: 0.85),
                    avatarRing: .white, ctaText: .white, connector: ink.opacity(0.25))
    }

    /// Translucent glass diamonds catching light in the corners.
    private var facets: some View {
        ZStack {
            diamond(size: 150, x: 120, y: -230, rot: 18, o: 0.5)
            diamond(size: 90, x: 150, y: -120, rot: -12, o: 0.35)
            diamond(size: 170, x: -130, y: 240, rot: -20, o: 0.45)
            diamond(size: 80, x: -150, y: 130, rot: 15, o: 0.3)
        }
    }

    private func diamond(size: CGFloat, x: CGFloat, y: CGFloat, rot: Double, o: Double) -> some View {
        Diamond()
            .fill(LinearGradient(colors: [.white.opacity(o), .white.opacity(o * 0.2)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Diamond().strokeBorder(.white.opacity(0.6), lineWidth: 1))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(rot))
            .offset(x: x, y: y)
    }
}

private struct Diamond: InsettableShape {
    var inset: CGFloat = 0
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.midY))
        p.closeSubpath()
        return p
    }
    func inset(by amount: CGFloat) -> some InsettableShape {
        var s = self; s.inset += amount; return s
    }
}

