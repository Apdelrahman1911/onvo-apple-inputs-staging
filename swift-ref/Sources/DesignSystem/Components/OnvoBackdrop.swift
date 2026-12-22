import SwiftUI

/// The shared ambient background for the unauthenticated surfaces (launch +
/// auth). A soft neutral `MeshGradient` (iOS 18+) gives the Liquid Glass controls
/// real depth to refract; an older OS falls back to a quiet linear gradient.
///
/// Launch and login render the *same* backdrop, so the transition between them is
/// seamless — only the foreground (wordmark → form) changes.
struct OnvoBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                MeshGradient(width: 3, height: 3, points: Self.points, colors: colors)
            } else {
                LinearGradient(colors: [Color(.secondarySystemBackground), Color(.systemBackground)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
    }

    private static let points: [SIMD2<Float>] =
        [[0, 0], [0.5, 0], [1, 0],
         [0, 0.5], [0.5, 0.5], [1, 0.5],
         [0, 1], [0.5, 1], [1, 1]]

    private var colors: [Color] {
        if scheme == .dark {
            return [c(0.06, 0.07, 0.11), c(0.04, 0.05, 0.08), c(0.09, 0.07, 0.12),
                    c(0.05, 0.06, 0.09), c(0.02, 0.02, 0.04), c(0.10, 0.08, 0.07),
                    c(0.07, 0.06, 0.11), c(0.04, 0.04, 0.06), c(0.11, 0.08, 0.06)]
        }
        return [c(0.93, 0.95, 1.00), c(0.97, 0.97, 0.99), c(0.91, 0.94, 1.00),
                c(0.98, 0.98, 1.00), c(1.00, 1.00, 1.00), c(1.00, 0.97, 0.95),
                c(0.95, 0.96, 1.00), c(0.99, 0.98, 0.98), c(1.00, 0.96, 0.93)]
    }
    private func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
}
