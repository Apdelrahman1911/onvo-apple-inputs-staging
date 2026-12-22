import SwiftUI

/// Sunset (Plus) — a clean dusk sky graded from deep indigo overhead down through
/// plum and rose to a warm amber horizon, with a single soft afterglow blooming
/// where the sun has just dropped below the edge. Centred "stage" composition; no
/// illustrated sun. Gradient-only so it stays crisp through `ImageRenderer`.
struct SunsetCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            // The sky — a rich vertical grade, dark overhead warming to the horizon.
            LinearGradient(stops: [
                .init(color: Color(red: 0.09, green: 0.07, blue: 0.24), location: 0.00),
                .init(color: Color(red: 0.24, green: 0.11, blue: 0.34), location: 0.34),
                .init(color: Color(red: 0.53, green: 0.17, blue: 0.40), location: 0.60),
                .init(color: Color(red: 0.87, green: 0.36, blue: 0.34), location: 0.80),
                .init(color: Color(red: 1.00, green: 0.56, blue: 0.30), location: 0.92),
                .init(color: Color(red: 1.00, green: 0.74, blue: 0.44), location: 1.00)],
                startPoint: .top, endPoint: .bottom)

            // Afterglow: one warm bloom at the horizon — a wide soft halo with a
            // tighter bright core, the light of a sun that's just set.
            SoftGlow(color: Color(red: 1.0, green: 0.62, blue: 0.40).opacity(0.5),
                     center: .init(x: 0.5, y: 1.06), radius: 520)
            SoftGlow(color: Color(red: 1.0, green: 0.82, blue: 0.55).opacity(0.55),
                     center: .init(x: 0.5, y: 1.06), radius: 280)

            // Faint warm haze catching on distant cloud near the horizon.
            HazeStreaks()

            // Gentle top shade keeps the white logo/type crisp against the sky;
            // a whisper at the very bottom protects the footer over the glow.
            LinearGradient(colors: [.black.opacity(0.28), .clear], startPoint: .top, endPoint: .center)
            LinearGradient(colors: [.clear, .black.opacity(0.22)],
                           startPoint: .init(x: 0.5, y: 0.85), endPoint: .bottom)

            VStack(spacing: 15) {
                CardChrome.logo(.white)
                Spacer(minLength: 0)
                CardPortrait(data: data, palette: .onColor(accent: Color(red: 1.0, green: 0.74, blue: 0.5)))
                Spacer(minLength: 0)
                CardChrome.footer(data, .white.opacity(0.85))
            }
            .padding(.vertical, 44).padding(.horizontal, 30)
        }
    }
}

/// A few soft horizontal haze bands near the horizon — thin warm light catching
/// on distant cloud. Radial-gradient fills, added with screen, so they stay a
/// glow rather than hard lines.
private struct HazeStreaks: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.blendMode = .screen
            let bands: [(y: CGFloat, h: CGFloat, a: Double)] = [
                (0.71, 12, 0.14), (0.80, 15, 0.18), (0.89, 20, 0.15)]
            for b in bands {
                let rect = CGRect(x: -20, y: size.height * b.y, width: size.width + 40, height: b.h)
                let shading = GraphicsContext.Shading.radialGradient(
                    Gradient(colors: [Color(red: 1.0, green: 0.86, blue: 0.62).opacity(b.a), .clear]),
                    center: CGPoint(x: rect.midX, y: rect.midY),
                    startRadius: 0, endRadius: size.width * 0.52)
                ctx.fill(Path(ellipseIn: rect), with: shading)
            }
        }
        .allowsHitTesting(false)
    }
}
