import SwiftUI

/// Search with a clear button, and a Cancel button while it is in use.
///
///     SearchField(text: $query, prompt: tr("games.search")) { isSearching = false }
struct SearchField: View {
    enum Surface {
        /// On a page.
        case fill
        /// Floating over content.
        case glass
    }

    @Binding private var text: String
    private let prompt: String
    private let surface: Surface
    private let isLoading: Bool
    private let focusesOnAppear: Bool
    private let hasShortcut: Bool
    private let onCancel: (() -> Void)?
    @FocusState private var isFocused: Bool

    /// - Parameters:
    ///   - isLoading: turns the magnifier into a spinner while results are on their way.
    ///   - focusesOnAppear: for a page that is opened in order to search.
    ///   - hasShortcut: Command-F on a keyboard leads here. For one field of a page.
    ///   - onCancel: runs after Cancel cleared the text and closed the keyboard.
    init(text: Binding<String>, prompt: String, surface: Surface = .fill, isLoading: Bool = false,
         focusesOnAppear: Bool = false, hasShortcut: Bool = false, onCancel: (() -> Void)? = nil) {
        _text = text
        self.prompt = prompt
        self.surface = surface
        self.isLoading = isLoading
        self.focusesOnAppear = focusesOnAppear
        self.hasShortcut = hasShortcut
        self.onCancel = onCancel
    }

    var body: some View {
        HStack(spacing: OnvoSpacing.xs) {
            field
            if isFocused {
                OnvoButton(tr("common.cancel"), kind: .plain) {
                    text = ""
                    isFocused = false
                    onCancel?()
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .keepsKeyboard()
        .onvoAnimation(OnvoMotion.control, value: isFocused)
        .onAppear { if focusesOnAppear { isFocused = true } }
        .background {
            if hasShortcut {
                Button(prompt) { isFocused = true }
                    .keyboardShortcut("f")
                    .opacity(0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private var field: some View {
        HStack(spacing: OnvoSpacing.sm) {
            ZStack {
                if isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Icon(.search, size: 20).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .frame(minWidth: 22)
            .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(OnvoColor.textTertiary))
                .onvoLabelFont(.callout)
                .foregroundStyle(OnvoColor.text)
                .tint(OnvoColor.accent)
                .focused($isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityAddTraits(.isSearchField)
            if !text.isEmpty {
                ClearButton {
                    text = ""
                    isFocused = true
                }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 2)
        .frame(minHeight: OnvoSize.touch)
        .modifier(SearchSurface(surface: surface))
        .contentShape(Capsule())
        .onTapGesture { isFocused = true }
    }
}

private struct SearchSurface: ViewModifier {
    let surface: SearchField.Surface

    @ViewBuilder
    func body(content: Content) -> some View {
        switch surface {
        case .fill: content.background(OnvoColor.fill, in: Capsule())
        case .glass: content.glass(.regular, in: Capsule(), interactive: true)
        }
    }
}
