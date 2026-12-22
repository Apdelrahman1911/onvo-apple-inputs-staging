import SwiftUI

/// Container (free) — the classic onvo card: a clean white content card floating
/// on onvo's brand-purple sky. Familiar, bold and on-brand; the boxed look most
/// people reach for. Uses the shared light-surface atoms so the content matches
/// the rest of the family.
struct ContainerCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            // onvo brand-purple sky, with a soft highlight up top for depth.
            LinearGradient(colors: [OnvoColor.brandGradientStart, OnvoColor.brandGradientEnd],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            SoftGlow(color: .white.opacity(0.16), center: .init(x: 0.5, y: 0.02), radius: 320)

            VStack(spacing: 20) {
                CardChrome.logo(.white)
                Spacer(minLength: 0)
                card
                Spacer(minLength: 0)
                CardChrome.footer(data, .white.opacity(0.9))
            }
            .padding(.vertical, 40).padding(.horizontal, 28)
        }
    }

    /// The white content card — Q&A (posts) or centred identity (profiles) laid
    /// on a light surface, lifted off the purple with a soft shadow.
    private var card: some View {
        Group {
            if data.kind == .post {
                QAConnectorBlock(data: data, palette: .lightSurface)
            } else {
                ProfileIdentityBlock(data: data, palette: .lightSurface)
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity)
        .background(.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 26, y: 14)
    }
}
