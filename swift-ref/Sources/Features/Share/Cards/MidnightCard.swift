import SwiftUI

/// Midnight (Plus) — a deep indigo night: a cool moonless glow over a faint,
/// refined scatter of stars. Content sits low over the dark (no boxed card).
struct MidnightCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.05, blue: 0.16),
                                    Color(red: 0.11, green: 0.08, blue: 0.25)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Starfield()
            // A cool glow high in the sky and a softer violet wash — the light the
            // stars sit in — replacing the old illustrated crescent moon.
            SoftGlow(color: Color(red: 0.42, green: 0.44, blue: 0.98).opacity(0.32),
                     center: .init(x: 0.82, y: 0.12), radius: 300)
            SoftGlow(color: Color(red: 0.55, green: 0.35, blue: 0.85).opacity(0.22),
                     center: .init(x: 0.18, y: 0.5), radius: 280)
            LinearGradient(colors: [.clear, .black.opacity(0.4)], startPoint: .center, endPoint: .bottom)

            CardEditorial(data: data, palette: .onColor(accent: Color(red: 0.70, green: 0.72, blue: 1.0)))
        }
    }
}

/// A deterministic scatter of faint stars — fixed seed so the export is stable.
/// Kept sparse and low-contrast so it reads as texture, not clip-art.
private struct Starfield: View {
    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRNG(seed: 42)
            for _ in 0..<58 {
                let x = Double.random(in: 0...size.width, using: &rng)
                let y = Double.random(in: 0...size.height, using: &rng)
                let r = Double.random(in: 0.5...1.6, using: &rng)
                let a = Double.random(in: 0.12...0.7, using: &rng)
                let rect = CGRect(x: x, y: y, width: r, height: r)
                ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(a)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Tiny reproducible PRNG so the starfield renders identically every time.
private struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 2685821657736338717 &+ 1 }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
}
