import SwiftUI

/// Live appearance + language controls. Demonstrates the full theming/i18n
/// stack: light/dark/system and en/ar with instant RTL flip. Persisted via
/// `AppSettings` (mirrors web cookies `onvo_theme` / `onvo_lang`).
struct AppearanceSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("appearance.theme")) {
                    Picker(tr("appearance.theme"), selection: themeBinding) {
                        Text(tr("appearance.light")).tag(ThemeChoice.light)
                        Text(tr("appearance.dark")).tag(ThemeChoice.dark)
                        Text(tr("appearance.system")).tag(ThemeChoice.system)
                    }
                    .pickerStyle(.segmented)
                }
                Section(tr("appearance.language")) {
                    Picker(tr("appearance.language"), selection: localeBinding) {
                        Text(tr("appearance.english")).tag(AppLocale.en)
                        Text(tr("appearance.arabic")).tag(AppLocale.ar)
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle(tr("appearance.theme"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("common.done")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var themeBinding: Binding<ThemeChoice> {
        Binding(get: { settings.theme }, set: { choice in
            settings.setTheme(choice)
            Task { try? await model.api.settings.setTheme(choice.rawValue) }
        })
    }
    private var localeBinding: Binding<AppLocale> {
        Binding(get: { settings.locale }, set: { locale in
            settings.setLocale(locale)
            Task { try? await model.api.settings.setLanguage(locale.rawValue) }
        })
    }
}
