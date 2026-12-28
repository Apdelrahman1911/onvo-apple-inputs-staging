import SwiftUI

/// A new email address. It counts at once and is confirmed with a link afterwards.
struct EmailEditor: View {
    let current: String
    @State private var email: String
    @State private var refusal: String?
    @State private var isSaving = false
    @State private var isSaved = false
    @State private var isSending = false
    @FocusState private var isFocused: Bool
    @Environment(SettingsStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    private var actions = SettingsActions()

    init(current: String) {
        self.current = current
        _email = State(initialValue: current)
    }

    private var typed: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    var body: some View {
        if isSaved { confirmation } else { form }
    }

    private var form: some View {
        SettingsEditor(tr("settings.account.email"), canSave: !typed.isEmpty && typed != current.lowercased(), isSaving: isSaving, save: save) {
            OnvoTextField(tr("settings.account.email"), text: $email, hint: tr("settings.security.emailUse"), error: refusal, isLatin: true)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isFocused)
                .onSubmit(save)
        }
        .onChange(of: email) { refusal = nil }
        .onAppear { isFocused = true }
    }

    /// Newer servers send the link by themselves, older ones do not, and the app can not tell.
    /// So it promises nothing and leaves the button to the person.
    private var confirmation: some View {
        SettingsEditor(tr("settings.account.email"), action: tr("verifyBanner.resend"), canSave: true, isSaving: isSending, save: sendLink) {
            EmptyState(icon: .mail, title: tr("settings.security.notVerified"),
                       message: tr("settings.security.emailUnverified", ["email": OnvoFormat.leftToRight(typed)])) {
                OnvoButton(tr("verifyBanner.later"), kind: .plain) { dismiss() }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func save() {
        guard !isSaving, !typed.isEmpty, typed != current.lowercased() else { return }
        guard AuthRules.isEmail(typed) else { return refusal = tr("settings.account.emailInvalid") }
        guard actions.isOnline() else { return }
        isFocused = false
        isSaving = true
        Task {
            defer { isSaving = false }
            guard await OwnerCheck.confirm() else { return }
            do {
                try await store.setEmail(typed)
                Haptics.play(.success)
                UIAccessibility.post(notification: .announcement,
                                     argument: tr("settings.account.fieldSaved", ["field": tr("settings.account.email")]))
                withOnvoAnimation { isSaved = true }
                await app.refreshStatus()
            } catch {
                refusal = switch (error as? APIError)?.httpStatus {
                case 409: tr("settings.security.emailTaken")
                case 400, 422: tr("settings.account.emailInvalid")
                default: SettingsActions.text(for: error, otherwise: "settings.account.actionError")
                }
            }
        }
    }

    private func sendLink() {
        guard !isSending, actions.isOnline() else { return }
        isSending = true
        Task {
            defer { isSending = false }
            if await VerificationMail.send(app) { dismiss() }
        }
    }
}

struct PhoneEditor: View {
    let current: String
    @State private var phone: String
    @State private var refusal: String?
    @State private var isSaving = false
    @FocusState private var isFocused: Bool
    @Environment(SettingsStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    private var actions = SettingsActions()

    init(current: String) {
        self.current = current
        _phone = State(initialValue: current)
    }

    var body: some View {
        SettingsEditor(tr("settings.account.phone"), canSave: !phone.isEmpty && phone != current, isSaving: isSaving, save: save) {
            OnvoTextField(tr("settings.account.phone"), text: $phone, prompt: "+966501234567", hint: tr("settings.security.phoneNote"),
                          error: refusal, isLatin: true)
                .textContentType(.telephoneNumber)
                .keyboardType(.phonePad)
                .focused($isFocused)
        }
        .onChange(of: phone) { refusal = nil }
        .onAppear { isFocused = true }
    }

    private func save() {
        guard !isSaving else { return }
        guard let number = AuthRules.phone(phone.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return refusal = tr("settings.security.phoneInvalid")
        }
        guard actions.isOnline() else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.setPhone(number)
                Haptics.play(.success)
                toasts.success(tr("settings.account.fieldSaved", ["field": tr("settings.account.phone")]))
                dismiss()
            } catch {
                refusal = switch (error as? APIError)?.httpStatus {
                case 409: tr("settings.security.phoneTaken")
                case 400, 422: tr("settings.security.phoneInvalid")
                default: SettingsActions.text(for: error, otherwise: "settings.account.actionError")
                }
            }
        }
    }
}

#if DEBUG
#Preview("Email") { Color.clear.sheet(isPresented: .constant(true)) { EmailEditor(current: "maya@example.com") }.previewsApp() }
#Preview("Phone") { Color.clear.sheet(isPresented: .constant(true)) { PhoneEditor(current: "") }.previewsApp() }
#endif
