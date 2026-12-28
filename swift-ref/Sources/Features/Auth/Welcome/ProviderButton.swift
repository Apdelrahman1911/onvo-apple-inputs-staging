import SwiftUI

/// How a way in stands on its page.
enum WayInLook {
    /// In a list, with the marks in one column.
    case row
    /// Alone in its line, mark and words together in the middle.
    case wide
    /// The same as the strongest button of the page.
    case strong
}

/// "Continue with Google".
struct ProviderButton: View {
    let provider: SignInProvider
    var look = WayInLook.row
    let isRunning: Bool
    let action: () -> Void

    var body: some View {
        WayInButton(title: title, look: look, isRunning: isRunning, action: action) { mark }
    }

    private var title: String {
        switch provider {
        case .apple: tr("auth.oauth.apple")
        case .google: tr("auth.oauth.google")
        case .twitter: tr("auth.oauth.x")
        }
    }

    @ViewBuilder
    private var mark: some View {
        switch provider {
        // Apple asks for its own symbol on this button.
        case .apple: Image(systemName: "apple.logo").resizable().scaledToFit().frame(width: 20, height: 22).offset(y: -1)
        case .google: Image("GoogleLogo").renderingMode(.original).resizable().scaledToFit().frame(width: 20, height: 20)
        case .twitter: Image("XLogo").renderingMode(.template).resizable().scaledToFit().frame(width: 18, height: 18)
        }
    }
}

struct WayInButton<Mark: View>: View {
    let title: String
    var look = WayInLook.row
    let isRunning: Bool
    let action: () -> Void
    @ViewBuilder var mark: () -> Mark
    @Environment(\.authSurface) private var surface

    var body: some View {
        Button(action: action) {
            Group {
                if look == .row {
                    words
                        .frame(maxWidth: .infinity)
                        // The marks stand in one column, and the text never runs into them.
                        .padding(.horizontal, 52)
                        .overlay(alignment: .leading) { sign.padding(.leading, 20) }
                } else {
                    HStack(spacing: 10) {
                        sign
                        words
                    }
                    .padding(.horizontal, OnvoSpacing.lg)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 6)
            .frame(minHeight: look == .row ? 52 : 56)
            .background(look == .strong ? OnvoColor.text : OnvoColor.fill, in: RoundedRectangle.onvo(28))
            .contentShape(RoundedRectangle.onvo(28))
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isRunning ? .updatesFrequently : [])
    }

    private var ink: Color { look == .strong ? surface : OnvoColor.text }

    private var words: some View {
        Text(title)
            .onvoLabelFont(.headline)
            .foregroundStyle(ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var sign: some View {
        Group {
            if isRunning { ProgressView().controlSize(.small).tint(ink) } else { mark() }
        }
        .foregroundStyle(ink)
        .frame(width: 24)
        .accessibilityHidden(true)
    }
}
