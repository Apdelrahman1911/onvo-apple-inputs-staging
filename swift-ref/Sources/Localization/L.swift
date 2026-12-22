import Foundation
import Observation

/// The localization engine. Mirrors the web dictionary 1:1: flat
/// `area.screen.element` keys and single-brace `{var}` interpolation (NOT
/// printf / stringsdict), so strings stay identical across web and iOS.
///
/// Tables are loaded from bundled `en.json` / `ar.json` (generated from the web
/// `en.ts` / `ar.ts` via `scripts/gen-localization.mjs`). A small built-in seed
/// keeps the app legible if the generated tables are missing. Unknown keys fall
/// back to the English string, then to the raw key.
@MainActor @Observable
final class L {
    static let shared = L()

    var locale: AppLocale = .en
    private var tables: [AppLocale: [String: String]] = [:]

    init() { reload() }

    /// `L.shared("auth.login.submit")` or with vars `L.shared("profile.joined", ["year": 2024])`.
    func callAsFunction(_ key: String, _ vars: [String: CustomStringConvertible] = [:]) -> String {
        let table = tables[locale]
        let template = table?[key] ?? tables[.en]?[key] ?? L.seed[locale]?[key] ?? L.seed[.en]?[key] ?? key
        return L.interpolate(template, vars)
    }

    func reload() {
        for loc in AppLocale.allCases {
            tables[loc] = Self.loadTable(loc)
        }
    }

    private static func loadTable(_ locale: AppLocale) -> [String: String] {
        guard let url = Bundle.main.url(forResource: locale.rawValue, withExtension: "json",
                                        subdirectory: "Localization")
            ?? Bundle.main.url(forResource: locale.rawValue, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let dict = try? JSONDecoder().decode([String: String].self, from: data)
        else { return seed[locale] ?? [:] }
        return dict
    }

    static func interpolate(_ template: String, _ vars: [String: CustomStringConvertible]) -> String {
        guard !vars.isEmpty, template.contains("{") else { return template }
        var result = template
        for (name, value) in vars {
            result = result.replacingOccurrences(of: "{\(name)}", with: value.description)
        }
        return result
    }
}

/// Convenience free function for terse call sites: `tr("shell.nav.timeline")`.
@MainActor func tr(_ key: String, _ vars: [String: CustomStringConvertible] = [:]) -> String {
    L.shared(key, vars)
}
