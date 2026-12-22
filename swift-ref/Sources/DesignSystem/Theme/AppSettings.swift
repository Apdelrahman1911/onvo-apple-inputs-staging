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

/// Supported app locales (exactly `en` and `ar`, like the web). Default `en`.
enum AppLocale: String, CaseIterable, Sendable {
    case en, ar

    var layoutDirection: LayoutDirection { self == .ar ? .rightToLeft : .leftToRight }
    var localeIdentifier: String { rawValue }
    /// Language name shown in its own script (not translated), per the web.
    var nativeName: String { self == .ar ? "العربية" : "English" }
}

/// App-wide appearance + language, persisted in `UserDefaults` and observed by
/// the SwiftUI tree. Mirrors the web's cookie keys (`onvo_theme`, `onvo_lang`).
@MainActor @Observable
final class AppSettings {
    private let defaults: UserDefaults
    private static let themeKey = "onvo_theme"
    private static let langKey = "onvo_lang"

    private(set) var theme: ThemeChoice
    private(set) var locale: AppLocale

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.theme = ThemeChoice(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .system
        self.locale = AppLocale(rawValue: defaults.string(forKey: Self.langKey) ?? "") ?? .en
    }

    var colorScheme: ColorScheme? { theme.colorScheme }
    var layoutDirection: LayoutDirection { locale.layoutDirection }
    var isRTL: Bool { locale == .ar }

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
    }
}
