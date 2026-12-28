import SwiftUI
import Observation

/// User-chosen appearance theme. `system` follows the OS (web represents this by
/// deleting the cookie; we represent it with `.system`).
enum ThemeChoice: String, CaseIterable, Sendable {
    case light, dark, system

    var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }
}

extension AppLocale {
    var layoutDirection: LayoutDirection { isRTL ? .rightToLeft : .leftToRight }
}

/// App-wide appearance + language, persisted in `UserDefaults` and observed by
/// the SwiftUI tree. Mirrors the web's cookie keys (`onvo_theme`, `onvo_lang`).
@MainActor @Observable
final class AppSettings {
    private let defaults: UserDefaults
    private static let themeKey = "onvo_theme"
    nonisolated static let langKey = "onvo_lang"

    private(set) var theme: ThemeChoice
    private(set) var locale: AppLocale

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.theme = ThemeChoice(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .system
        self.locale = AppLocale.known(defaults.string(forKey: Self.langKey)) ?? .ofDevice
    }

    var colorScheme: ColorScheme? { theme.colorScheme }
    var layoutDirection: LayoutDirection { locale.layoutDirection }
    var isRTL: Bool { locale.isRTL }

    func setTheme(_ choice: ThemeChoice) {
        theme = choice
        if choice == .system {
            defaults.removeObject(forKey: Self.themeKey)
        } else {
            defaults.set(choice.rawValue, forKey: Self.themeKey)
        }
    }

    func setLocale(_ newLocale: AppLocale) {
        locale = newLocale
        defaults.set(newLocale.rawValue, forKey: Self.langKey)
        L.shared.locale = newLocale
        // For what the phone shows without the app.
        SharedStore.language = newLocale
        PushButtons.register()
    }
}
