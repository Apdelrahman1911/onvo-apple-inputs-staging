import SwiftUI

/// The page of one question: what is asked, the field, and the way on above the keyboard.
struct StepPage<Content: View, Actions: View>: View {
    let title: String
    var text: String?
    @ViewBuilder var content: () -> Content
    @ViewBuilder var actions: () -> Actions
    @Environment(\.authSurface) private var surface

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                    Text(title)
                        .onvoFont(.largeTitle)
                        .foregroundStyle(OnvoColor.text)
                        .accessibilityAddTraits(.isHeader)
                    if let text {
                        Text(text).onvoFont(.body).foregroundStyle(OnvoColor.textSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.top, OnvoSpacing.sm)
            .padding(.bottom, OnvoSpacing.xl)
            .readableWidth(AuthLayout.column)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .bottomActionBar { actions() }
        .background(surface.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        // The way back is an arrow. Its word would be in the language of the phone, not of the app.
        .toolbarRole(.editor)
    }
}

enum AuthLayout {
    /// Forms stay narrow on an iPad.
    static let column: CGFloat = 440
}

/// A quiet way out next to the main one: another account, a new code.
struct StepLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .onvoFont(.label)
                .foregroundStyle(OnvoColor.text)
                .underline(color: OnvoColor.textTertiary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }
}

/// Whom a code was sent to, with the way to change it.
struct SentTo: View {
    let account: String
    /// What the button does, for VoiceOver.
    let change: String
    let action: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: OnvoSpacing.md) { parts(isWide: true) }
            VStack(alignment: .leading, spacing: 0) { parts(isWide: false) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func parts(isWide: Bool) -> some View {
        Text(verbatim: OnvoFormat.leftToRight(account))
            .onvoFont(.headline)
            .foregroundStyle(OnvoColor.text)
            .lineLimit(isWide ? 1 : nil)
            .fixedSize(horizontal: false, vertical: true)
        StepLink(title: tr("auth.code.change"), action: action).accessibilityLabel(change)
    }
}

/// How far a new account is, in the navigation bar.
struct StepProgress: View {
    let step: Int
    let count: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(1...count, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? OnvoColor.ring : OnvoColor.fillPressed)
                    .frame(width: index == step ? 26 : 14, height: 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("auth.step.progress", ["step": step, "count": count]))
    }
}

private struct AuthSurfaceKey: EnvironmentKey {
    static let defaultValue = OnvoColor.canvas
}

extension EnvironmentValues {
    /// The background of the sign-in: the page itself, or a sheet over the app.
    var authSurface: Color {
        get { self[AuthSurfaceKey.self] }
        set { self[AuthSurfaceKey.self] = newValue }
    }
}
