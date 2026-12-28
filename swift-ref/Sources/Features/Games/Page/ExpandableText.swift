import SwiftUI

/// Text of a person that shows its first lines. "Read more" appears only when something is cut off.
struct ExpandableText: View {
    let text: String
    var lines = 4
    var style = OnvoTextStyle.body
    var color = OnvoColor.textSecondary

    @State private var isOpen = false
    @State private var shownHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    private var isCut: Bool { fullHeight > shownHeight + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            Text(verbatim: text)
                .onvoFont(style)
                .foregroundStyle(color)
                .lineLimit(isOpen ? nil : lines)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
                .background(alignment: .top) {
                    // The same text at its full height, to know whether lines are missing.
                    Text(verbatim: text)
                        .onvoFont(style)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                        .hidden()
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .autoDirection(text)
            if isCut || isOpen {
                Button { withOnvoAnimation { isOpen.toggle() } } label: {
                    Text(tr(isOpen ? "games.page.showLess" : "games.page.readMore"))
                        .onvoLabelFont(.meta, weight: .semibold)
                        .foregroundStyle(OnvoColor.text)
                        .touchHeight(from: 24)
                }
                .buttonStyle(.pressable)
            }
        }
    }
}
