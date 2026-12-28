import Foundation
import Observation

/// Looks up the app's words in the chosen language. Views read it through `tr`, so they
/// follow a change of language at once.
@MainActor @Observable
final class L {
    static let shared = L()

    var locale: AppLocale = .en {
        didSet {
            AppLocale.current = locale
            if locale != oldValue { table = Self.read(locale) }
        }
    }
    @ObservationIgnored private var table = L.read(.en)

    private static func read(_ locale: AppLocale) -> StringTable {
        StringTable(directory: Bundle.onvo.url(forResource: "Localization", withExtension: nil), languages: [AppLocale.en.rawValue, locale.rawValue])
    }

    func callAsFunction(_ key: String, _ values: [String: CustomStringConvertible] = [:]) -> String {
        StringTable.fill(table.text(key, language: locale.rawValue), values, language: locale.rawValue)
    }

    func callAsFunction(_ key: String, count: Int, _ values: [String: CustomStringConvertible] = [:]) -> String {
        let text = table.plural(key, count: count, language: locale.rawValue)
        let number = OnvoFormat.grouped(count, in: locale)
        return StringTable.fill(text, values.merging(["count": number]) { given, _ in given }, language: locale.rawValue)
    }
}

/// `tr("inbox.title")`, or with values `tr("stories.replyingTo", ["name": name])`.
@MainActor func tr(_ key: String, _ values: [String: CustomStringConvertible] = [:]) -> String {
    L.shared(key, values)
}

/// The plural form for a number: `tr("games.plays", count: 3)` gives "3 plays".
/// `{count}` is filled in unless the caller passes its own.
@MainActor func tr(_ key: String, count: Int, _ values: [String: CustomStringConvertible] = [:]) -> String {
    L.shared(key, count: count, values)
}
