import SwiftUI

/// A gentle opacity "breathe" on the placeholder shapes themselves — clean and
/// never janky, unlike a gradient band floating over the card.
private struct Shimmer: ViewModifier {
    @State private var dim = false
    func body(content: Content) -> some View {
        content
            .opacity(dim ? 0.45 : 1)
            .animation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true), value: dim)
            .onAppear { dim = true }
    }
}

extension View {
    /// Native skeleton look: a redacted placeholder that gently pulses. iOS has
    /// `.redacted(reason: .placeholder)` built in; the pulse is the polish on top.
    func skeleton() -> some View { redacted(reason: .placeholder).modifier(Shimmer()) }
}

private extension Color { static let skeletonFill = Color(.tertiarySystemFill) }

/// Placeholder feed card shown while the timeline's first page loads.
struct SkeletonThreadCard: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            HStack(spacing: OnvoSpacing.sm) {
                Circle().fill(Color.skeletonFill).frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(Color.skeletonFill).frame(width: 130, height: 11)
                    Capsule().fill(Color.skeletonFill).frame(width: 90, height: 9)
                }
                Spacer()
            }
            RoundedRectangle(cornerRadius: 6).fill(Color.skeletonFill).frame(maxWidth: .infinity).frame(height: 12)
            RoundedRectangle(cornerRadius: 6).fill(Color.skeletonFill).frame(maxWidth: .infinity).frame(height: 12)
            RoundedRectangle(cornerRadius: 6).fill(Color.skeletonFill).frame(width: 180, height: 12)
            RoundedRectangle(cornerRadius: OnvoRadius.lg).fill(Color.skeletonFill).frame(height: 150).padding(.top, 4)
        }
        .padding(OnvoSpacing.lg)
        // Match the real ThreadCard surface (OnvoColor.cardFill) so the background
        // doesn't visibly shift shade when the skeleton swaps to loaded cards.
        .background(OnvoColor.cardFill(scheme),
                    in: RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous))
        .skeleton()
    }
}

/// Placeholder story rings shown while stories load (the rail starts empty otherwise).
struct StoriesSkeleton: View {
    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            ForEach(0..<6, id: \.self) { _ in
                VStack(spacing: 6) {
                    Circle().fill(Color.skeletonFill).frame(width: 62, height: 62)
                    Capsule().fill(Color.skeletonFill).frame(width: 42, height: 8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, OnvoSpacing.md).padding(.vertical, OnvoSpacing.sm)
        .skeleton()
    }
}
