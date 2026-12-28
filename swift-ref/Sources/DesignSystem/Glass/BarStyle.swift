import SwiftUI

extension View {
    /// The one primary action of a navigation bar.
    /// - Parameter isWord: before iOS 26 a word needs a capsule, and an icon a circle.
    @ViewBuilder
    func prominentBarButton(isWord: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glassProminent).tint(OnvoColor.action)
        } else {
            buttonStyle(.borderedProminent).buttonBorderShape(isWord ? .capsule : .circle).tint(OnvoColor.action)
        }
    }

    /// The title of the system's bar, with one quiet line below it where the system has a place
    /// for one. Titles are never drawn by hand.
    @ViewBuilder
    func barTitle(_ title: String, subtitle: String?) -> some View {
        if #available(iOS 26.0, *) {
            navigationTitle(title)
                .navigationSubtitle(Text(verbatim: subtitle ?? "").font(OnvoFont.font(.regular, size: 12)))
        } else {
            navigationTitle(title)
        }
    }
}
