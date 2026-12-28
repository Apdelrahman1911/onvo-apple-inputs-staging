import SwiftUI

/// A link in a post, as one line. Pictures from other sites are not loaded: that would tell
/// them who is reading.
struct LinkCard: View {
    let target: LinkTarget

    var body: some View {
        Link(destination: target.url) {
            line
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(tr("media.openLink", ["site": target.site]))
    }

    private var line: some View {
        HStack(spacing: OnvoSpacing.md) {
            mark
                .frame(width: 40, height: 40)
                .background(OnvoColor.fillPressed, in: RoundedRectangle.onvo(OnvoRadius.md))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: target.site).onvoFont(.label).foregroundStyle(OnvoColor.text)
                if !target.path.isEmpty {
                    Text(verbatim: target.path).onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .lineLimit(1)
            // Addresses are written from left to right in every language.
            .environment(\.layoutDirection, .leftToRight)
            Spacer(minLength: 0)
            Icon(.arrowUpRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
        }
        .padding(OnvoRadius.xl - OnvoRadius.md)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
    }

    @ViewBuilder private var mark: some View {
        if target.youTubeID != nil {
            SocialMark(.yt, size: 20)
        } else {
            Icon(.globe, size: 22).foregroundStyle(OnvoColor.textSecondary)
        }
    }
}
