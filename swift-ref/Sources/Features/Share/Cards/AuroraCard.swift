import SwiftUI

/// Aurora (Plus) — a deep polar night lit by a real aurora curtain: feathered
/// vertical striations of light shifting from emerald through teal to violet
/// across the upper sky, melting into darkness. Content sits low on the night
/// (no boxed card). Built from gradients only (no blur) so it stays crisp
/// through `ImageRenderer`.
struct AuroraCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            // Deep polar night — near-black overhead with the faintest cool lift.
            LinearGradient(stops: [
                .init(color: Color(red: 0.02, green: 0.03, blue: 0.08), location: 0.0),
                .init(color: Color(red: 0.04, green: 0.07, blue: 0.17), location: 0.5),
                .init(color: Color(red: 0.02, green: 0.03, blue: 0.07), location: 1.0)],
                startPoint: .top, endPoint: .bottom)

            // The aurora itself — an ambient wash plus striated light columns.
            AuroraCurtain()

            // A cool reflection pooling low, grounding the scene.
            SoftGlow(color: Color(red: 0.20, green: 0.72, blue: 0.64).opacity(0.14),
                     center: .init(x: 0.5, y: 0.94), radius: 300)

            // Legibility scrim over the lower content.
            LinearGradient(colors: [.clear, .black.opacity(0.5)], startPoint: .center, endPoint: .bottom)

            CardEditorial(data: data, palette: .onColor(accent: Color(red: 0.52, green: 0.95, blue: 0.80)))
        }
    }
}

/// The aurora light: a broad, feathered ambient band that unifies the scene, and
/// a set of soft vertical columns that shift emerald → teal → cyan → violet the
/// way a real curtain striates. Deterministic (fixed seed) so every export is
/// identical.
private struct AuroraCurtain: View {
    /// The classic aurora colour march, left (green) to right (violet).
    private static let hues: [Color] = [
        Color(red: 0.28, green: 0.96, blue: 0.56),
        Color(red: 0.20, green: 0.90, blue: 0.74),
        Color(red: 0.30, green: 0.82, blue: 0.96),
        Color(red: 0.48, green: 0.62, blue: 1.00),
        Color(red: 0.66, green: 0.48, blue: 0.98)]

    var body: some View {
        ZStack {
            // Broad ambient glow — a wide horizontal colour wash, feathered top
            // and bottom so it melts into the night instead of banding.
            Rectangle()
                .fill(LinearGradient(colors: Self.hues.map { $0.opacity(0.5) },
                                     startPoint: .leading, endPoint: .trailing))
                .frame(height: 240)
                .mask(LinearGradient(colors: [.clear, .white, .white, .clear],
                                     startPoint: .top, endPoint: .bottom))
                .offset(y: -150)
                .blendMode(.screen)

            // The striations — feathered columns of light, brightest mid-height.
            Canvas { ctx, size in
                ctx.blendMode = .plusLighter
                var rng = SeededRNG(seed: 9)
                let count = 16
                for i in 0..<count {
                    let t = CGFloat(i) / CGFloat(count - 1)
                    let x = size.width * (0.03 + 0.94 * t) + CGFloat.random(in: -12...12, using: &rng)
                    let w = CGFloat.random(in: 24...54, using: &rng)
                    let topY = size.height * CGFloat.random(in: 0.01...0.10, using: &rng)
                    let botY = size.height * CGFloat.random(in: 0.42...0.58, using: &rng)
                    let alpha = Double.random(in: 0.09...0.20, using: &rng)
                    let hue = Self.hues[min(Self.hues.count - 1, Int(t * CGFloat(Self.hues.count)))]
                    let rect = CGRect(x: x - w / 2, y: topY, width: w, height: botY - topY)
                    let shading = GraphicsContext.Shading.linearGradient(
                        Gradient(stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: hue.opacity(alpha), location: 0.78),
                            .init(color: .clear, location: 1.0)]),
                        startPoint: CGPoint(x: rect.midX, y: rect.minY),
                        endPoint: CGPoint(x: rect.midX, y: rect.maxY))
                    ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: shading)
                }
            }
            .blendMode(.screen)
            .allowsHitTesting(false)
        }
    }
}

/// Tiny reproducible PRNG so the aurora renders identically every time.
private struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 2685821657736338717 &+ 1 }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
}
