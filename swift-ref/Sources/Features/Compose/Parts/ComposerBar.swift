import SwiftUI

extension View {
    /// The bar of a sheet in which something is written: a way out, what it is, and the one action.
    /// - Parameter canCancel: false while the request is on its way and nobody can take it back.
    func composerBar(_ title: String, action: String, isReady: Bool = true, isBusy: Bool = false, canCancel: Bool = true,
                     onCancel: @escaping () -> Void, onAction: @escaping () -> Void) -> some View {
        modifier(ComposerBar(title: title, action: action, isReady: isReady, isBusy: isBusy, canCancel: canCancel,
                             onCancel: onCancel, onAction: onAction))
    }
}

private struct ComposerBar: ViewModifier {
    let title: String
    let action: String
    let isReady: Bool
    let isBusy: Bool
    let canCancel: Bool
    let onCancel: () -> Void
    let onAction: () -> Void

    func body(content: Content) -> some View {
        NavigationStack {
            content
                .background(OnvoColor.sheet.ignoresSafeArea())
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { buttons }
        }
    }

    @ToolbarContentBuilder
    private var buttons: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(action: onCancel) { Label(tr("confirm.cancel"), onvo: .close) }
                .tint(OnvoColor.text)
                .disabled(!canCancel)
                .keyboardShortcut(.cancelAction)
        }
        ToolbarItem(placement: .confirmationAction) {
            if isBusy {
                ProgressView().tint(OnvoColor.text).accessibilityLabel(action)
            } else {
                Button(action: onAction) {
                    // On the word itself: in light mode the bar would make it white.
                    Text(action)
                        .onvoLabelFont(.label, weight: .semibold)
                        .foregroundStyle(isReady ? OnvoColor.onAction : OnvoColor.textTertiary)
                        .padding(.horizontal, 4)
                }
                .prominentBarButton(isWord: true)
                .disabled(!isReady)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
    }
}
