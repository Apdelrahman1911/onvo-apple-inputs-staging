import SwiftUI

/// Spotlight (Plus) — a dark stage with a single soft pool of light where the
/// subject stands. Centred and theatrical, but built from feathered glow rather
/// than a hard illustrated beam.
struct SpotlightCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.11, green: 0.11, blue: 0.14),
                                    Color(red: 0.02, green: 0.02, blue: 0.04)],
                           startPoint: .top, endPoint: .bottom)
            // The pool of light: a warm-white wash on the subject with a tighter,
            // brighter core — the whole "beam" implied by the falloff.
            SoftGlow(color: Color(red: 0.98, green: 0.93, blue: 0.80).opacity(0.20),
                     center: .init(x: 0.5, y: 0.34), radius: 300)
            SoftGlow(color: .white.opacity(0.12),
                     center: .init(x: 0.5, y: 0.30), radius: 150)

            VStack(spacing: 15) {
                CardChrome.logo(.white)
                Spacer(minLength: 0)
                CardPortrait(data: data, palette: .onColor(accent: .white), avatarRing: .white.opacity(0.8))
                Spacer(minLength: 0)
                CardChrome.footer(data, .white.opacity(0.75))
            }
            .padding(.vertical, 42).padding(.horizontal, 30)
        }
    }
}
