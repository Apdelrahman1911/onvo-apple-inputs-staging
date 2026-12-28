import SwiftUI

/// The result of a link from a mail: a picture, what happened, and one way on.
struct LinkOutcome<Actions: View>: View {
    enum Art {
        case icon(OnvoIcon)
        case empty(EmptyArt)
    }

    let art: Art
    let title: String
    let text: String
    @ViewBuilder var actions: () -> Actions
    @Environment(\.authSurface) private var surface
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.lg) {
                if !typeSize.isAccessibilitySize { picture }
                Text(title)
                    .onvoFont(.title)
                    .foregroundStyle(OnvoColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text(text).onvoFont(.body).foregroundStyle(OnvoColor.textSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, OnvoSpacing.xl)
            .padding(.vertical, OnvoSpacing.xl)
            .readableWidth(AuthLayout.column)
        }
        .scrollBounceBehavior(.basedOnSize)
        .bottomActionBar { actions() }
        .background(surface.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var picture: some View {
        switch art {
        case .icon(let icon):
            Icon(icon, filled: true, size: 44)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(OnvoColor.onAction)
                .frame(width: 88, height: 88)
                .background(OnvoColor.action, in: Circle())
        case .empty(let art):
            EmptyArtView(art: art, size: 112)
        }
    }
}
