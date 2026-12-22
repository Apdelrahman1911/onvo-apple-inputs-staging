import SwiftUI

/// Request the email, enter its code and a new password, then return to sign-in.
struct ForgotPasswordSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    private enum Step { case request, submit, done }
    @State private var step: Step = .request
    @State private var identifier = ""
    @State private var code = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var working = false

    private var passwordValid: Bool { (8...256).contains(newPassword.count) }
    private var account: String { identifier.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var resetCode: String {
        String(code.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
    }
    private var passwordsMatch: Bool { newPassword == confirmPassword }
    private var canSubmit: Bool {
        !account.isEmpty && resetCode.count == 8 && passwordValid && passwordsMatch
    }

    var body: some View {
        // Presented as a full-screen cover from AuthView, so this renders as a
        // proper in-layout page (not a bottom sheet) — the reset is a task with
        // 3 steps + validation, and a half-height sheet gets in its own way as
        // keyboards, code fields, and confirmation views come and go.
        NavigationStack {
            Form {
                switch step {
                case .request: requestStep
                case .submit:  submitStep
                case .done:    doneStep
                }
            }
            .navigationTitle(tr("auth.forgot.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("auth.forgot.backToLogin")) { dismiss() }
                }
            }
        }
    }

    // MARK: - Step 1: request a code

    @ViewBuilder private var requestStep: some View {
        Section {
            TextField(tr("auth.forgot.identifierLabel"), text: $identifier)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.emailAddress)
        } footer: {
            Text(tr("auth.forgot.description"))
        }
        primaryButton(tr("auth.forgot.submit"), pending: tr("auth.forgot.submitPending"),
                      enabled: !account.isEmpty, action: request)
    }

    // MARK: - Step 2: enter code + new password (confirmed)

    @ViewBuilder private var submitStep: some View {
        Section {
            TextField(tr("auth.reset.codePlaceholder"), text: $code)
                .textContentType(.oneTimeCode)
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.characters)
                .onChange(of: code) { _, _ in
                    if code != resetCode { code = resetCode }
                }
                .autocorrectionDisabled()
        } header: {
            Text(tr("auth.reset.codeLabel"))
        } footer: {
            Text(tr("auth.forgot.sentText", ["identifier": identifier]))
        }

        Section {
            SecureField(tr("auth.reset.newPasswordPlaceholder"), text: $newPassword)
                .textContentType(.newPassword)
            SecureField(tr("auth.reset.confirmPlaceholder"), text: $confirmPassword)
                .textContentType(.newPassword)
        } header: {
            Text(tr("auth.reset.newPasswordLabel"))
        } footer: {
            // Live inline validation so errors are obvious before submitting.
            if !newPassword.isEmpty, !passwordValid {
                Text(tr("auth.reset.errorLength")).foregroundStyle(.red)
            } else if !confirmPassword.isEmpty, !passwordsMatch {
                Text(tr("auth.reset.errorMatch")).foregroundStyle(.red)
            }
        }

        primaryButton(tr("auth.reset.submit"), pending: tr("auth.reset.submitPending"),
                      enabled: canSubmit, action: submit)

        Section {
            Button(tr("auth.forgot.differentAccount")) {
                withAnimation(.snappy) { resetToRequest() }
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(.secondary)
            .disabled(working)
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Step 3: done

    @ViewBuilder private var doneStep: some View {
        Section {
            VStack(spacing: OnvoSpacing.md) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(OnvoColor.brand)
                Text(tr("auth.reset.success"))
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, OnvoSpacing.lg)
            .listRowBackground(Color.clear)
        }
        primaryButton(tr("auth.forgot.backToLogin"), pending: tr("auth.forgot.backToLogin"),
                      enabled: true) { dismiss() }
    }

    // MARK: - Prominent brand button (full-width, colored — not a plain row)

    private func primaryButton(_ title: String, pending: String, enabled: Bool,
                               action: @escaping () -> Void) -> some View {
        Section {
            Button(action: action) {
                HStack(spacing: OnvoSpacing.sm) {
                    if working { ProgressView().tint(.white) }
                    Text(working ? pending : title).fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(OnvoColor.brand)
            .disabled(working || !enabled)
            .listRowInsets(EdgeInsets(top: OnvoSpacing.sm, leading: OnvoSpacing.lg,
                                      bottom: OnvoSpacing.sm, trailing: OnvoSpacing.lg))
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Actions

    private func resetToRequest() {
        step = .request
        code = ""; newPassword = ""; confirmPassword = ""
    }

    private func request() {
        working = true
        Task {
            defer { working = false }
            do {
                // Unknown accounts receive the same success response.
                try await model.requestPasswordReset(identifier: account)
                withAnimation(.snappy) { step = .submit }
            } catch {
                toasts.error(tr("auth.reset.errorGeneric"))
            }
        }
    }

    private func submit() {
        guard passwordValid else { toasts.error(tr("auth.reset.errorLength")); return }
        guard passwordsMatch else { toasts.error(tr("auth.reset.errorMatch")); return }
        working = true
        Task {
            do {
                try await model.submitPasswordReset(identifier: account, code: resetCode, newPassword: newPassword)
                withAnimation(.snappy) { step = .done }
            } catch let e as APIError {
                toasts.error(e.message.isEmpty ? tr("auth.reset.errorGeneric") : e.message)
            } catch {
                toasts.error(tr("toast.networkError"))
            }
            working = false
        }
    }
}
