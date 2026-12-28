import SwiftUI

/// Overlapping faces of a room, a group or the people who liked something, with "+3" for
/// the ones that do not fit.
struct AvatarStack: View {
    struct Person: Identifiable, Hashable {
        let id: String
        let name: String
        let avatarUrl: String?
    }

    private let people: [Person]
    private let max: Int
    private let total: Int
    private let size: CGFloat
    private let border: Color

    /// - Parameters:
    ///   - max: how many faces are drawn.
    ///   - total: how many people there are, when `people` holds only the first ones.
    ///   - border: the color behind the stack, which separates the faces.
    init(_ people: [Person], max: Int = 3, total: Int? = nil, size: CGFloat = 28, border: Color = OnvoColor.canvas) {
        self.people = people
        self.max = max
        self.total = Swift.max(total ?? people.count, people.count)
        self.size = size
        self.border = border
    }

    init(_ authors: [Author], max: Int = 3, total: Int? = nil, size: CGFloat = 28, border: Color = OnvoColor.canvas) {
        self.init(authors.map { Person(id: $0.id, name: $0.name, avatarUrl: $0.avatarUrl) },
                  max: max, total: total, size: size, border: border)
    }

    private var shown: ArraySlice<Person> { people.prefix(max) }
    private var hiddenCount: Int { total - shown.count }

    var body: some View {
        HStack(spacing: -size * 0.28) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, person in
                Avatar(url: person.avatarUrl, name: person.name, size: size)
                    .modifier(StackedFace(border: border, isSquare: AvatarShape(person.avatarUrl).isSquare))
                    // The first face is on top, so it is the one that is seen in full.
                    .zIndex(Double(shown.count - index))
                    .transition(.scale.combined(with: .opacity))
            }
            if hiddenCount > 0 { counter }
        }
        .onvoAnimation(OnvoMotion.control, value: shown.map(\.id))
        .accessibilityElement()
        .accessibilityLabel((shown.map(\.name) + (hiddenCount > 0 ? ["+\(hiddenCount)"] : [])).joined(separator: ", "))
    }

    private var counter: some View {
        Text(verbatim: hiddenCount > 99 ? "99+" : "+\(hiddenCount)")
            .font(OnvoFont.font(.semibold, size: size * 0.38))
            .monospacedDigit()
            .foregroundStyle(OnvoColor.textSecondary)
            .padding(.horizontal, size * 0.18)
            .frame(minWidth: size, minHeight: size)
            .background(OnvoColor.fillPressed, in: Capsule())
            .background(border, in: Capsule())
            .modifier(StackedFace(border: border))
            .environment(\.layoutDirection, .leftToRight)
    }
}

private struct StackedFace: ViewModifier {
    let border: Color
    var isSquare = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if isSquare {
            content.background(border, in: AvatarShape(isSquare: true).inset(by: -2))
        } else {
            content.background(border, in: Capsule().inset(by: -2))
        }
    }
}
