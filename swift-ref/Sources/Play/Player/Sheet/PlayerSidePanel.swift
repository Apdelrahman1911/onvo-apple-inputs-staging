import SwiftUI

/// The sheet beside the game, on iPad and in landscape. The game stays visible next to it.
struct PlayerSidePanel: View {
    let ui: PlayerUI
    private static let maxWidth: CGFloat = 402
    private static let maxHeight: CGFloat = 716
    @AccessibilityFocusState private var isFocused: Bool

    private var panel: PlayerPanel? {
        guard ui.usesSidePanel, ui.session.panel != .invite || ui.back != nil else { return nil }
        return ui.session.panel
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            if let panel {
                Color.black.opacity(0.18)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                PlayerPanelView(ui: ui, panel: panel, onClose: close)
                    .frame(maxWidth: Self.maxWidth, maxHeight: Self.maxHeight)
                    .background(OnvoColor.sheet.opacity(0.72), in: RoundedRectangle.onvo(OnvoRadius.card))
                    .glass(.regular, in: RoundedRectangle.onvo(OnvoRadius.card))
                    .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
                    .padding(OnvoSpacing.md)
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.isModal)
                    .accessibilityFocused($isFocused)
                    .accessibilityAction(.escape, close)
                    .onAppear { isFocused = true }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .onvoAnimation(OnvoMotion.layout, value: panel != nil)
        .environment(\.colorScheme, .dark)
        .tint(OnvoColor.text)
    }

    private func close() { ui.session.panel = nil }
}
