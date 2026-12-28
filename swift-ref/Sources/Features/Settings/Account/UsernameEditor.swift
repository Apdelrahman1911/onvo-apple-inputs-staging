import SwiftUI

/// A new username. The old address stops working with it, so that is said before.
struct UsernameEditor: View {
    private enum Check: Equatable { case none, checking, free, taken, failed }

    let current: String
    private let api: OnvoAPI
    @State private var name: String
    @State private var check = Check.none
    @State private var refusal: String?
    @State private var isSaving = false
    @State private var typing = Debouncer(delay: .milliseconds(500))
    @FocusState private var isFocused: Bool
    @Environment(SettingsStore.self) private var store
    @Environment(Relationships.self) private var people
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    private var actions = SettingsActions()

    init(current: String, api: OnvoAPI) {
        self.current = current
        self.api = api
        _name = State(initialValue: current)
    }

    private var isValid: Bool { UsernameRules.isValid(name) }
    private var isChanged: Bool { name != current }

    var body: some View {
        SettingsEditor(tr("settings.account.username"), canSave: isValid && isChanged && check != .taken, isSaving: isSaving, save: save) {
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                OnvoTextField(tr("settings.account.username"), text: $name, prefix: "@", error: problem, isLatin: true)
                    .textContentType(.username)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($isFocused)
                    .onSubmit { if isValid, isChanged, check != .taken { save() } }
                if problem == nil { state }
            }
            InfoNote(tr("settings.security.usernameNote", ["link": link]), icon: .link)
        }
        .onChange(of: name) { typed() }
        .onAppear { isFocused = true }
        .onDisappear { typing.cancel() }
    }

    private var link: String {
        OnvoFormat.leftToRight(MemberAddress.text(MemberAddress.profile(isValid ? name : current)))
    }

    private var problem: String? {
        if let refusal { return refusal }
        if check == .taken { return tr("settings.account.usernameTaken") }
        return isChanged && !name.isEmpty && !isValid ? tr("settings.account.usernameInvalid") : nil
    }

    @ViewBuilder
    private var state: some View {
        switch check {
        case .none, .taken: EmptyView()
        case .checking: Hint(tr("settings.security.checking"), icon: .hourglass)
        case .free: Hint(tr("settings.security.available", ["handle": OnvoFormat.leftToRight("@" + name)]), icon: .checkCircle, tone: .success)
        case .failed: Hint(tr("settings.security.checkFailed"), icon: .alert, tone: .warning)
        }
    }

    /// The server allows few of these questions, so only a finished and valid name is asked for.
    private func typed() {
        refusal = nil
        typing.cancel()
        // Pasted handles come with an @ and spaces around them.
        let clean = name.trimmingCharacters(in: CharacterSet(charactersIn: "@").union(.whitespacesAndNewlines))
        guard clean == name else { return name = clean }
        guard isValid, isChanged else { return check = .none }
        check = .checking
        let asked = name
        typing {
            let isFree = try? await api.settings.checkUsername(asked)
            guard asked == name, !Task.isCancelled else { return }
            check = isFree.map { $0 ? .free : .taken } ?? .failed
        }
    }

    private func save() {
        guard !isSaving, actions.isOnline() else { return }
        typing.cancel()
        isSaving = true
        let wanted = name
        Task {
            defer { isSaving = false }
            do {
                try await store.setUsername(wanted)
            } catch {
                switch (error as? APIError)?.httpStatus {
                case 409: check = .taken
                case 400, 422: refusal = tr("settings.account.usernameInvalid")
                default: refusal = SettingsActions.text(for: error, otherwise: "settings.account.actionError")
                }
                if check == .checking { check = .none }
                return
            }
            Haptics.play(.success)
            app.toasts.success(tr("settings.account.fieldSaved", ["field": tr("settings.account.username")]))
            people.ownProfileChanged()
            dismiss()
            await app.refreshStatus()
        }
    }
}
