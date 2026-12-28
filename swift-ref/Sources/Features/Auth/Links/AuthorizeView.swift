import SwiftUI

/// "Sign in with ONVO" in another app of ours: who asks, which account it gets, yes or no.
struct AuthorizeView: View {
    private let request: AuthorizeRequest?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    /// The server knows the app, but not this address.
    @State private var isRefused = false
    @State private var hasFailed = false
    @State private var isWorking = false

    init(url: URL) { request = AuthorizeRequest(url) }

    var body: some View {
        Group {
            if let request, !isRefused {
                question(request)
            } else {
                // Nothing here opens the address. It could lead anywhere.
                LinkOutcome(art: .empty(.locked), title: tr("auth.consent.invalid"),
                            text: tr("auth.consent.invalidDescription") + "\n" + tr("auth.consent.retry")) {
                    OnvoButton(tr("common.close"), kind: .secondary, size: .large, fullWidth: true) { dismiss() }
                }
            }
        }
        .environment(\.authSurface, OnvoColor.sheet)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isWorking)
    }

    private func question(_ request: AuthorizeRequest) -> some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.xl) {
                HStack(spacing: -14) {
                    Icon(.computer, filled: true, size: 32)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(OnvoColor.text)
                        .frame(width: 76, height: 76)
                        .background(OnvoColor.fill, in: Circle())
                    Avatar(url: user?.avatarUrl, name: name, size: 76)
                        .overlay(Circle().strokeBorder(OnvoColor.sheet, lineWidth: 4).padding(-4))
                }
                .accessibilityHidden(true)
                VStack(spacing: OnvoSpacing.sm) {
                    Text(tr("auth.consent.title")).onvoFont(.title).foregroundStyle(OnvoColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(tr("auth.consent.question", ["app": request.appName]))
                        .onvoFont(.body)
                        .foregroundStyle(OnvoColor.textSecondary)
                }
                VStack(spacing: 2) {
                    Text(verbatim: name).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                    if let username = user?.username {
                        Text(verbatim: OnvoFormat.leftToRight("@" + username)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
                if hasFailed { Hint(tr("auth.consent.error"), icon: .alert, tone: .danger) }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, OnvoSpacing.xl)
            .padding(.vertical, OnvoSpacing.xxl)
            .readableWidth(AuthLayout.column)
        }
        .scrollBounceBehavior(.basedOnSize)
        .bottomActionBar {
            // Side by side the name of the app would not fit.
            VStack(spacing: OnvoSpacing.sm) {
                OnvoButton(tr("auth.consent.continue", ["app": request.appName]), size: .large, fullWidth: true, isLoading: isWorking) {
                    approve(request)
                }
                OnvoButton(tr("confirm.cancel"), kind: .secondary, size: .large, fullWidth: true) { leave(to: request.refusal) }
                    .disabled(isWorking)
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
    }

    private var user: Status.User? { app.status?.user }
    private var name: String { user?.displayName ?? user?.username ?? "" }

    private func approve(_ request: AuthorizeRequest) {
        guard !isWorking else { return }
        isWorking = true
        hasFailed = false
        Task {
            defer { isWorking = false }
            do {
                let code = try await app.api.auth.authorizeApp(clientID: request.clientID, redirectURI: request.redirectURI)
                Haptics.play(.success)
                leave(to: request.approval(code: code))
            } catch {
                guard let error = APIError.shown(error) else { return }
                if error.httpStatus == 400 { isRefused = true } else { hasFailed = true }
            }
        }
    }

    /// Straight to the system: the address belongs to another app, also when it is on our site.
    private func leave(to url: URL?) {
        dismiss()
        if let url { UIApplication.shared.open(url) }
    }
}

#if DEBUG
#Preview("ONVO TV") {
    AuthorizeView(url: URL(string: "https://onvo.me/authorize?client_id=tv&redirect_uri=onvotv://auth&state=1")!).previewsApp()
}
#Preview("Unknown") { AuthorizeView(url: URL(string: "https://onvo.me/authorize?client_id=x")!).previewsApp() }
#endif
