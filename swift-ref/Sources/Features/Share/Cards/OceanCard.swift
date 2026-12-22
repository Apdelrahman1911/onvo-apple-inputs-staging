import SwiftUI

/// Ocean (Plus) — deep sea. Cool light filtering down through the water over a
/// dark teal-to-navy base; content rests on the open water (no boxed card).
struct OceanCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.20, blue: 0.32),
                                    Color(red: 0.02, green: 0.09, blue: 0.20)],
                           startPoint: .top, endPoint: .bottom)
            // Light from the surface — cyan pouring in from above, a bluer glow off
            // to the side — instead of illustrated surf.
            SoftGlow(color: Color(red: 0.35, green: 0.85, blue: 0.92).opacity(0.34),
                     center: .init(x: 0.5, y: -0.04), radius: 360)
            SoftGlow(color: Color(red: 0.20, green: 0.55, blue: 0.85).opacity(0.30),
                     center: .init(x: 0.88, y: 0.32), radius: 300)
            LinearGradient(colors: [.clear, .black.opacity(0.4)], startPoint: .center, endPoint: .bottom)

            CardEditorial(data: data, palette: .onColor(accent: Color(red: 0.45, green: 0.88, blue: 0.95)))
        }
    }
}
