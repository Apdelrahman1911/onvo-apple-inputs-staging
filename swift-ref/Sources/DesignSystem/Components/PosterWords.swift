import SwiftUI

/// Words as large as a poster, in lines that stand close to each other. They are as large as the longest line allows.
struct PosterWords: View {
    let lines: [String]
    let size: CGFloat
    @Environment(\.locale) private var locale

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([1, 0.92, 0.84, 0.76, 0.68, 0.6, 0.52, 0.44], id: \.self) { words(size * $0) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
    }

    private func words(_ size: CGFloat) -> some View {
        let isLatin = AppLocale(rawValue: locale.identifier).hasOnvoLetters, size = isLatin ? size : size * 0.84, room: CGFloat = 16
        return VStack(alignment: .leading, spacing: isLatin ? -size * 0.2 - room : -room) {
            ForEach(lines, id: \.self) { line in
                // A small line below each one: without it the lower ends of its letters are cut.
                (Text(verbatim: line).font(OnvoFont.font(.semibold, size: size)).tracking(isLatin ? -size * 0.042 : 0)
                    + Text(verbatim: "\n ").font(.system(size: room * 0.8)))
                    .fixedSize()
            }
        }
        .padding(.bottom, -room)
    }
}
