import SwiftUI

/// Edits a single account field (username / email / phone) with validation and
/// a live username-availability check.
struct EditFieldView: View {
    enum Field { case username, email, phone }
    let field: Field
    let initial: String
    var onSaved: (String) -> Void = { _ in }

    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var value: String
    @State private var available: Bool?
    @State private var checking = false
    @State private var saving = false

    init(field: Field, initial: String, onSaved: @escaping (String) -> Void = { _ in }) {
        self.field = field; self.initial = initial; self.onSaved = onSaved
        _value = State(initialValue: initial)
    }

    private var label: String {
        switch field { case .username: tr("settings.account.username"); case .email: tr("settings.account.email"); case .phone: tr("settings.account.phone") }
    }

    var body: some View {
        Form {
            Section {
                TextField(label, text: $value)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(field == .email ? .emailAddress : (field == .phone ? .phonePad : .default))
                if field == .username, !value.isEmpty, value != initial {
                    if checking { Label("…", systemImage: "ellipsis").font(.caption).foregroundStyle(.secondary) }
                    else if available == true { Label(tr("settings.account.connectedYes"), systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.green) }
                    else if available == false { Label(tr("settings.account.usernameTaken"), systemImage: "xmark.circle.fill").font(.caption).foregroundStyle(OnvoColor.destructive) }
                }
            }
            Section {
                Button(saving ? tr("settings.account.save") + "…" : tr("settings.account.save")) { save() }
                    .disabled(saving || value.isEmpty || value == initial || (field == .username && available == false))
            }
        }
        .navigationTitle(tr("settings.account.editField", ["field": label]))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: value) { await checkUsername() }
    }

    private func checkUsername() async {
        guard field == .username, !value.isEmpty, value != initial else { available = nil; return }
        checking = true
        try? await Task.sleep(for: .milliseconds(300))
        if Task.isCancelled { return }
        available = try? await model.api.settings.checkUsername(value)
        checking = false
    }

    private func save() {
        saving = true
        Task {
            do {
                switch field {
                case .username: try await model.api.settings.setUsername(value)
                case .email: try await model.api.settings.setEmail(value)
                case .phone: try await model.api.settings.setPhone(value)
                }
                onSaved(value); await model.refreshStatus(); dismiss()
            } catch let e as APIError { toasts.error(e.message) } catch { toasts.error(tr("toast.networkError")) }
            saving = false
        }
    }
}
