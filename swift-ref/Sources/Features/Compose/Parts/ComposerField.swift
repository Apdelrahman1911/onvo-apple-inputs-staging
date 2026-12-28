import SwiftUI

/// The text of a post. It has no frame and no limit to its height: the page scrolls.
struct ComposerField: View {
    @Binding var text: String
    let prompt: String
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(OnvoColor.textTertiary), axis: .vertical)
            .onvoFont(.title2, weight: .regular)
            .lineSpacing(3)
            .foregroundStyle(OnvoColor.text)
            .tint(OnvoColor.ring)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            // An empty field follows the app, a text follows its own script.
            .environment(\.layoutDirection, textDirection)
    }

    private var textDirection: LayoutDirection {
        guard text.contains(where: \.isLetter) else { return direction }
        return TextDirection.isRTL(text) ? .rightToLeft : .leftToRight
    }
}

/// How much text is left. It stays away until the end comes near, and never blocks typing.
struct SpaceLeft: View {
    let space: PostLength.Space

    var body: some View {
        switch space {
        case .plenty:
            EmptyView()
        case .left(let count):
            words(tr("feed.composer.left", count: count), count: count, color: OnvoColor.textSecondary)
        case .over(let count):
            words(tr("feed.composer.over", count: count), count: count, color: OnvoColor.danger)
        }
    }

    private func words(_ text: String, count: Int, color: Color) -> some View {
        Text(text)
            .onvoFont(.caption)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(count)))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}
