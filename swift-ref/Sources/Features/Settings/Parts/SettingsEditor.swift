import SwiftUI

/// A sheet that changes one thing: a title, a few fields and one button.
struct SettingsEditor<Content: View>: View {
    private let title: String
    private let action: String
    private let canSave: Bool
    private let isSaving: Bool
    private let isTall: Bool
    private let save: () -> Void
    private let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter isTall: for several fields, which need the whole height next to the keyboard.
    init(_ title: String, action: String? = nil, canSave: Bool, isSaving: Bool, isTall: Bool = false,
         save: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.action = action ?? tr("settings.account.save")
        self.canSave = canSave
        self.isSaving = isSaving
        self.isTall = isTall
        self.save = save
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title)
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.lg) { content }
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.vertical, OnvoSpacing.md)
                    .readableWidth(480)
            }
            .scrollBounceBehavior(.basedOnSize)
            .bottomActionBar {
                OnvoButton(action, size: .large, fullWidth: true, isLoading: isSaving, action: save).disabled(!canSave)
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents(isTall || typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .interactiveDismissDisabled(isSaving)
    }
}
