import Foundation

/// A language of the app. Every folder in `Resources/Localization` is one, so a new language needs
/// no code: see "Languages" in the README.
struct AppLocale: RawRepresentable, Hashable, Sendable {
    /// As Apple and the web name it: `en`, `pt-BR`, `zh-Hans`.
    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }

    static let en = AppLocale(rawValue: "en")
    static let ar = AppLocale(rawValue: "ar")

    // MARK: Which there are

    /// English first, then the others by the name they have for themselves.
    static let all: [AppLocale] = {
        let folder = Bundle.onvo.url(forResource: "Localization", withExtension: nil)
        let found = folder.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        let others = found.filter { !$0.hasPrefix(".") && $0 != en.rawValue }.map(AppLocale.init)
        return [en] + others.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }()

    /// The language that was chosen in the app, while it still exists.
    static func known(_ code: String?) -> AppLocale? { all.first { $0.rawValue == code } }

    /// The first language of the device that the app speaks. Portuguese from Portugal finds the one from Brazil.
    static var ofDevice: AppLocale {
        let best = Bundle.preferredLocalizations(from: all.map(\.rawValue), forPreferences: Locale.preferredLanguages).first
        return known(best) ?? .en
    }

    /// The language on the screen, for code that no view gives one to. The whole interface is drawn
    /// again when it changes.
    static var current: AppLocale {
        get { store.value }
        set { store.value = newValue }
    }

    private static let store = Store()

    private final class Store: @unchecked Sendable {
        private let lock = NSLock()
        private var language = AppLocale.en

        var value: AppLocale {
            get { lock.withLock { language } }
            set { lock.withLock { language = newValue } }
        }
    }

    // MARK: What it is like

    /// `zh` of `zh-Hans`.
    var base: String { String(rawValue.prefix { $0 != "-" }) }

    var isRTL: Bool { ["ar", "fa", "he", "ur"].contains(base) }

    /// Whether ONVO's own face has the letters. The system's face stands in for the others.
    var hasOnvoLetters: Bool {
        !["ar", "bn", "el", "fa", "he", "hi", "ja", "ko", "ru", "th", "uk", "ur", "vi", "zh"].contains(base)
    }

    /// ONVO's face has only some of the letters, and a word would be written in two faces.
    var mixesFaces: Bool { base == "vi" }

    /// Its own name, such as "Español".
    var name: String { name(in: self) }

    /// Its name in another language.
    func name(in language: AppLocale) -> String {
        let locale = Locale(identifier: language.rawValue)
        guard let name = locale.localizedString(forIdentifier: rawValue) else { return rawValue }
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }

    /// For dates and numbers. Every language prints the digits 0 to 9, like the web client.
    func format(is24Hour: Bool = false) -> Locale {
        let hours = is24Hour ? ["hours=h23"] : []
        let options = self == .en ? hours : hours + ["numbers=latn"]
        let id = rawValue.replacingOccurrences(of: "-", with: "_")
        return Locale(identifier: options.isEmpty ? id : id + "@" + options.joined(separator: ";"))
    }
}
