import SwiftUI
import AuthenticationServices

/// Sign-in / sign-up. A Liquid-Glass-driven screen: a soft mesh-gradient ground
/// behind floating glass controls, the three providers (Apple · Google · X) with
/// their real marks — full-width on login, a compact circular row on sign-up —
/// glass capsule inputs, and a single solid primary action. Errors surface as
/// native toasts (no inline labels). No brand-purple chrome.
struct AuthView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL

    enum Mode { case login, signup }
    @State private var mode: Mode = .login
    @State private var showForgot = false
    @State private var apple = AppleSignIn()

    @State private var identifier = ""
    @State private var email = ""
    @State private var username = ""
    @State private var displayName = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var loading: LoadAction?
    @FocusState private var focused: Field?
    private enum Field { case identifier, username, email, displayName, password }
    /// Which action is in flight, so the spinner shows on the pressed control and
    /// the others dim. `nil` = idle.
    private enum LoadAction: Equatable { case apple, google, twitter, submit }
    private var isBusy: Bool { loading != nil }

    var body: some View {
        ZStack(alignment: .top) {
            OnvoBackdrop()
            ScrollView {
                VStack(spacing: OnvoSpacing.xl) {
                    header
                    GlassContainer(spacing: 14) {
                        VStack(spacing: OnvoSpacing.md) {
                            providers
                            divider
                            fields
                            submitButton
                            if mode == .login {
                                Button(tr("auth.login.forgot")) { showForgot = true }
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 2)
                                    .disabled(isBusy)
                            }
                            if mode == .signup { termsHint }
                        }
                    }
                }
                .padding(.horizontal, OnvoSpacing.xl)
                .padding(.top, 8)
                .padding(.bottom, OnvoSpacing.xl)
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity)
                .animation(.snappy, value: mode)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                // The footer (switch sign-in ⇄ sign-up) sits at the page bottom only
                // when nothing is focused. The moment a field is focused it's hidden,
                // so it never rides up and floats above the keyboard.
                Group {
                    if focused == nil {
                        footer
                            .padding(.bottom, OnvoSpacing.sm)
                            .frame(maxWidth: .infinity)
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: focused == nil)
            }

            helpMenu
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, OnvoSpacing.lg)
        }
        // Tap anywhere outside a field/button dismisses the keyboard. A plain
        // tap gesture yields to controls (they consume their own taps), so this
        // only fires on empty space.
        .contentShape(Rectangle())
        .onTapGesture { focused = nil }
        .fullScreenCover(isPresented: $showForgot) { ForgotPasswordSheet() }
    }

    // MARK: Header — bigger wordmark, no title; a concise description only.

    private var header: some View {
        VStack(spacing: OnvoSpacing.md) {
            Image("OnvoWordmark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(height: 54)
                .foregroundStyle(.primary)
                .accessibilityLabel(OnvoConfig.Brand.appName)
            Text(tr(mode == .login ? "auth.login.description" : "auth.signup.description"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, OnvoSpacing.lg)
    }

    private var helpMenu: some View {
        Menu {
            Button { open("terms") } label: { Label(tr("auth.help.terms"), systemImage: "doc.text") }
            Button { open("privacy") } label: { Label(tr("auth.help.privacy"), systemImage: "lock.shield") }
            Button { open("help") } label: { Label(tr("auth.help.support"), systemImage: "questionmark.circle") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .glass(.regular, in: Circle())
        }
        .accessibilityLabel(tr("auth.help.menu"))
    }

    // MARK: Providers — full-width labeled on login; compact circular row on sign-up.

    @ViewBuilder
    private var providers: some View {
        if mode == .signup {
            HStack(spacing: 16) {
                circleProvider(kind: .apple, action: startApple) {
                    Image(systemName: "apple.logo").font(.system(size: 20)).foregroundStyle(.primary)
                }
                circleProvider(kind: .google, action: { startProvider("google") }) {
                    Image("GoogleLogo").renderingMode(.original).resizable().scaledToFit().frame(width: 22, height: 22)
                }
                circleProvider(kind: .twitter, action: { startProvider("twitter") }) {
                    Image("XLogo").renderingMode(.template).resizable().scaledToFit().frame(width: 19, height: 19).foregroundStyle(.primary)
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 10) {
                providerButton(tr("auth.oauth.apple"), kind: .apple, action: startApple) {
                    Image(systemName: "apple.logo").font(.system(size: 18)).foregroundStyle(.primary)
                }
                providerButton(tr("auth.oauth.google"), kind: .google, action: { startProvider("google") }) {
                    Image("GoogleLogo").renderingMode(.original).resizable().scaledToFit()
                }
                providerButton(tr("auth.oauth.x"), kind: .twitter, action: { startProvider("twitter") }) {
                    Image("XLogo").renderingMode(.template).resizable().scaledToFit().foregroundStyle(.primary)
                }
            }
        }
    }

    private func providerButton<Logo: View>(_ title: String, kind: LoadAction, action: @escaping () -> Void,
                                             @ViewBuilder logo: () -> Logo) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if loading == kind {
                    ProgressView().tint(.primary)
                } else {
                    logo().frame(width: 19, height: 19)
                }
                Text(title).font(.callout.weight(.medium)).foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .contentShape(Capsule())
            .glass(.regular, in: Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(isBusy)
        .opacity(isBusy && loading != kind ? 0.5 : 1)
    }

    private func circleProvider<Logo: View>(kind: LoadAction, action: @escaping () -> Void,
                                            @ViewBuilder logo: () -> Logo) -> some View {
        Button(action: action) {
            Group {
                if loading == kind { ProgressView().tint(.primary) } else { logo() }
            }
            .frame(width: 60, height: 60)
            .contentShape(Circle())
            .glass(.regular, in: Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(isBusy)
        .opacity(isBusy && loading != kind ? 0.5 : 1)
    }

    private var divider: some View {
        HStack(spacing: OnvoSpacing.md) {
            line
            Text(tr("common.or"))
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .tracking(1.0)
                .foregroundStyle(.secondary)
            line
        }
        .padding(.vertical, 2)
    }
    private var line: some View { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1) }

    // MARK: Inputs

    @ViewBuilder
    private var fields: some View {
        if mode == .signup {
            glassField(tr("auth.signup.usernamePlaceholder"), text: $username, field: .username,
                       icon: "at", content: .username, autocap: false)
            glassField(tr("auth.signup.emailPlaceholder"), text: $email, field: .email,
                       icon: "envelope", content: .emailAddress, keyboard: .emailAddress, autocap: false)
            glassField(tr("auth.signup.displayNamePlaceholder"), text: $displayName, field: .displayName,
                       icon: "person.text.rectangle", content: .name)
        } else {
            glassField(tr("auth.login.identifierPlaceholder"), text: $identifier, field: .identifier,
                       icon: "person", content: .username, autocap: false)
        }
        passwordField(tr(mode == .login ? "auth.login.passwordPlaceholder" : "auth.signup.passwordPlaceholder"))
    }

    private func glassField(_ placeholder: String, text: Binding<String>, field: Field, icon: String,
                            content: UITextContentType? = nil, keyboard: UIKeyboardType = .default,
                            autocap: Bool = true) -> some View {
        fieldChrome(focused == field) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(.secondary).frame(width: 22)
            TextField(placeholder, text: text)
                .font(.body)
                .textContentType(content)
                .keyboardType(keyboard)
                .textInputAutocapitalization(autocap ? .sentences : .never)
                .autocorrectionDisabled(!autocap)
                .focused($focused, equals: field)
        }
    }

    private func passwordField(_ placeholder: String) -> some View {
        fieldChrome(focused == .password) {
            Image(systemName: "lock").font(.system(size: 16)).foregroundStyle(.secondary).frame(width: 22)
            Group {
                if showPassword { TextField(placeholder, text: $password) }
                else { SecureField(placeholder, text: $password) }
            }
            .font(.body)
            .textContentType(mode == .login ? .password : .newPassword)
            .focused($focused, equals: .password)
            .submitLabel(.go)
            .onSubmit(submit)
            Button { showPassword.toggle() } label: {
                Image(systemName: showPassword ? "eye.slash" : "eye")
                    .font(.system(size: 15)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func fieldChrome<V: View>(_ active: Bool, @ViewBuilder _ content: () -> V) -> some View {
        HStack(spacing: 10) { content() }
            .padding(.horizontal, 16)
            .frame(height: 54)
            .glass(.regular, in: Capsule())
            .overlay {
                Capsule().strokeBorder(Color.primary.opacity(active ? 0.35 : 0), lineWidth: 1.5)
            }
            .animation(.easeInOut(duration: 0.15), value: active)
    }

    // MARK: Primary action + terms

    private var submitButton: some View {
        Button(action: submit) {
            HStack(spacing: 8) {
                if loading == .submit { ProgressView().tint(scheme == .dark ? .black : .white) }
                Text(submitTitle).font(.headline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .foregroundStyle(scheme == .dark ? .black : .white)
            .background(Color.primary, in: Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(isBusy)
        .opacity(isBusy && loading != .submit ? 0.5 : 1)
        .padding(.top, OnvoSpacing.xs)
    }

    private var termsHint: some View {
        let terms = OnvoConfig.webBaseURL.appendingPathComponent("terms").absoluteString
        let privacy = OnvoConfig.webBaseURL.appendingPathComponent("privacy").absoluteString
        let raw = tr("auth.signup.terms", ["terms": terms, "privacy": privacy])
        let text = (try? AttributedString(markdown: raw)) ?? AttributedString(raw)
        return Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .tint(.primary)
            .multilineTextAlignment(.center)
            .padding(.top, 2)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Text(tr(mode == .login ? "auth.login.footerPrefix" : "auth.signup.footerPrefix"))
                .foregroundStyle(.secondary)
            Button(tr(mode == .login ? "auth.login.footerLink" : "auth.signup.footerLink")) {
                withAnimation(.snappy) {
                    mode = mode == .login ? .signup : .login
                    password = ""
                }
            }
            .fontWeight(.semibold)
            .foregroundStyle(.primary)
            .disabled(isBusy)
        }
        .font(.subheadline)
    }

    private var submitTitle: String {
        if loading == .submit { return tr(mode == .login ? "auth.login.submitPending" : "auth.signup.submitPending") }
        return tr(mode == .login ? "auth.login.submit" : "auth.signup.submit")
    }

    // MARK: Actions

    private func open(_ path: String) { openURL(OnvoConfig.webBaseURL.appendingPathComponent(path)) }

    private func startApple() {
        guard loading == nil else { return }
        loading = .apple
        Task {
            do {
                let cred = try await apple.signIn()
                guard let data = cred.identityToken, let token = String(data: data, encoding: .utf8) else {
                    throw APIError(httpStatus: 0, rawCode: "internal_error", message: tr("auth.oauth.appleFailed"))
                }
                try await model.signInWithApple(identityToken: token,
                    firstName: cred.fullName?.givenName, lastName: cred.fullName?.familyName, email: cred.email)
            } catch let e as APIError { toasts.error(e.message) }
            catch { if !isAppleCancellation(error) { toasts.error(tr("auth.oauth.appleFailed")) } }
            loading = nil
        }
    }

    private func startProvider(_ provider: String) {
        guard loading == nil else { return }
        loading = provider == "google" ? .google : .twitter
        Task {
            do { try await model.signInWithProvider(provider) }
            catch let e as APIError { toasts.error(e.message) }
            catch is CancellationError {}
            catch {
                // A user-cancelled ASWebAuthenticationSession (tap Cancel or swipe
                // the sheet away) isn't a failure — no toast. Only surface the
                // network-error toast for actual transport/auth failures.
                if !isWebAuthCancellation(error) { toasts.error(tr("toast.networkError")) }
            }
            loading = nil
        }
    }

    /// Treat a user-cancelled Apple sheet as a no-op, not an error.
    private func isAppleCancellation(_ error: Error) -> Bool {
        let e = error as NSError
        return e.domain == "com.apple.AuthenticationServices.AuthorizationError" && e.code == 1001
    }

    /// User dismissed the Google/X web-auth sheet (Cancel, swipe away, or the
    /// system's "won't allow to sign in" prompt tapped Cancel). Same treatment
    /// as `isAppleCancellation` — no-op, not an error toast. Also folds in
    /// `URLError.userCancelledAuthentication`, which `OAuthWebSession` synthesises
    /// when the session ends without a callback or a native error.
    private func isWebAuthCancellation(_ error: Error) -> Bool {
        if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin { return true }
        if let e = error as? URLError, e.code == .userCancelledAuthentication { return true }
        let n = error as NSError
        return n.domain == ASWebAuthenticationSessionErrorDomain && n.code == ASWebAuthenticationSessionError.canceledLogin.rawValue
    }

    private func submit() {
        guard loading == nil else { return }
        if mode == .login {
            guard !identifier.isEmpty, !password.isEmpty else { toasts.error(tr("auth.login.errorEmpty")); return }
        } else {
            guard !username.isEmpty, !email.isEmpty, password.count >= 8 else { toasts.error(tr("auth.login.errorEmpty")); return }
        }
        loading = .submit
        Task {
            do {
                if mode == .login {
                    try await model.login(identifier: identifier, password: password)
                } else {
                    try await model.register(username: username, email: email, password: password,
                                             displayName: displayName.isEmpty ? nil : displayName)
                }
            } catch let error as APIError {
                toasts.error(mode == .login ? loginMessage(for: error) : error.message)
            }
            catch { toasts.error(tr("toast.networkError")) }
            loading = nil
        }
    }

    /// Map a login failure to a clean, LOCALIZED hint. Reads the structured
    /// `error.details.reason` the server sends and picks the right copy:
    ///   invalid_password → "wrong password, try or reset"
    ///   oauth_only       → "sign in with {providers}" (email OR no-email variant)
    ///   no_credentials   → "no way to sign in — contact support"
    ///   rate_limited     → "too many attempts, wait or reset"
    /// Unknown reasons fall back to a generic bad-credentials message.
    private func loginMessage(for e: APIError) -> String {
        if e.code == .rateLimited { return tr("auth.login.errorRateLimited") }
        let reason = e.details?["reason"]?.string
        // Legacy stub: no password, no OAuth, no email. There's nothing to
        // reset — steer them to support instead of a wrong-password loop.
        if reason == "no_credentials" { return tr("auth.login.errorNoCredentials") }
        if reason == "oauth_only" {
            let providers = e.details?["providers"]?.array?.compactMap { $0.string } ?? []
            let list = providers.isEmpty
                ? "social sign-in"
                : providers.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " / ")
            // Explicitly flag when no email is on file — password reset
            // isn't an option, so we shouldn't hint at it.
            let hasEmail = e.details?["has_email"]?.bool
            if hasEmail == false {
                return tr("auth.login.errorOauthNoEmail", ["providers": list])
            }
            return tr("auth.login.errorOauth", ["providers": list])
        }
        if reason == "invalid_password" { return tr("auth.login.errorPassword") }
        // Fallback for older servers or unrecognized reasons — treat bad-cred
        // statuses as "check password or reset" instead of the raw API string.
        switch e.httpStatus {
        case 400, 401, 404, 422: return tr("auth.login.errorPassword")
        default: return e.message.isEmpty ? tr("auth.login.errorFailed") : e.message
        }
    }
}
