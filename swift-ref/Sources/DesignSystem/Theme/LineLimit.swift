import SwiftUI

extension View {
    /// A line limit that gives way at accessibility sizes, where one line holds only a few letters.
    func lineLimit(_ lines: Int, large: Int) -> some View {
        modifier(AdaptiveLineLimit(lines: lines, large: large))
    }
}

private struct AdaptiveLineLimit: ViewModifier {
    let lines: Int
    let large: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.lineLimit(typeSize.isAccessibilitySize ? large : lines)
    }
}
