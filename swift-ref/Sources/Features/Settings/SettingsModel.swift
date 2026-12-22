import SwiftUI
import Observation

/// Loads the account + preferences payload once and exposes typed preferences
/// with per-section persistence.
@MainActor @Observable
final class SettingsModel {
    var info: SettingsInfo?
    var prefs = Preferences.default
    var loading = false
    var loaded = false
    private(set) var privateAccount = false
    private(set) var savingPrivacy = false

    func load(_ api: OnvoAPI) async {
        guard !loaded else { return }
        loading = true; defer { loading = false }
        if let info = try? await api.settings.get() {
            self.info = info
            privateAccount = info.preferences?.privacyStatus == "private"
            self.prefs = Preferences.from(info.preferences)
            loaded = true
        }
    }

    func setPrivate(_ enabled: Bool, model: AppModel) async {
        guard loaded, !savingPrivacy, enabled != privateAccount else { return }
        savingPrivacy = true
        defer { savingPrivacy = false }
        do {
            try await model.api.settings.setPrivacyStatus(enabled ? "private" : "public")
            privateAccount = enabled
            if !enabled { model.updateRequestCount(0) }
            model.relationshipsChanged()
        } catch {
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    var savingSafety = false

    func saveSafety(_ api: OnvoAPI, key: Preferences.Safety.CodingKeys,
                    path: WritableKeyPath<Preferences.Safety, Bool>, enabled: Bool) async {
        guard !savingSafety else { return }
        savingSafety = true
        defer { savingSafety = false }
        let previous = prefs.safety[keyPath: path]
        prefs.safety[keyPath: path] = enabled
        do {
            try await api.settings.setSafety(key, enabled: enabled)
        } catch {
            prefs.safety[keyPath: path] = previous
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    func saveInbox(_ api: OnvoAPI) async {
        do { try await api.settings.setInbox(prefs.inbox) }
        catch { ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError")) }
    }
    func saveNotifications(_ api: OnvoAPI) async {
        do { try await api.settings.setNotifications(prefs.notifications) }
        catch { ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError")) }
    }
}
