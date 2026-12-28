import Foundation

/// The app's words, without any interface code around them.
///
/// `<language>/<area>.json` holds them as `{"key": "text"}`. English has every key, and it stands in
/// for a text that another language does not have yet.
struct StringTable: Sendable {
    private let words: [String: [String: String]]

    init(words: [String: [String: String]]) {
        self.words = words
    }

    /// Only these languages are read, because nobody looks at two at a time.
    init(directory: URL?, languages: Set<String>) {
        var words: [String: [String: String]] = [:]
        for language in languages {
            guard let folder = directory?.appendingPathComponent(language),
                  let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { continue }
            words[language] = files.filter { $0.pathExtension == "json" }.reduce(into: [:]) { all, file in
                all.merge(Self.decode([String: String].self, at: file) ?? [:]) { first, _ in first }
            }
        }
        self.words = words
    }

    private static func decode<T: Decodable>(_ type: T.Type, at url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    /// The text for a key, in English when the language has none, otherwise the key itself.
    func text(_ key: String, language: String) -> String {
        words[language]?[key] ?? words["en"]?[key] ?? key
    }

    /// The form of `key` that fits a number: `key.one`, `key.few` and so on, else `key.other`.
    func plural(_ key: String, count: Int, language: String) -> String {
        let form = key + "." + PluralCategory(count, language: language).rawValue
        return words[language]?[form] ?? words[language]?[key + ".other"] ?? text(key, language: language)
    }

    // MARK: Values

    /// Puts values into `{name}` places. Each place is filled once, so a game called
    /// "{count}" stays what it is.
    static func fill(_ template: String, _ values: [String: CustomStringConvertible], language: String) -> String {
        guard !values.isEmpty, template.contains("{") else { return template }
        var result = ""
        var rest = template[...]
        while let open = rest.firstIndex(of: "{") {
            result += rest[..<open]
            let name = rest.index(after: open)
            guard let close = rest[name...].firstIndex(of: "}") else {
                rest = rest[open...]
                break
            }
            if let value = values[String(rest[name..<close])] {
                // The sign belongs to the name. Left outside, it would stand on its other side.
                if result.hasSuffix("@") {
                    result.removeLast()
                    result += handle(value.description, language: language)
                } else {
                    result += isolated(value.description, language: language)
                }
                rest = rest[rest.index(after: close)...]
            } else {
                result += "{"
                rest = rest[name...]
            }
        }
        return result + rest
    }

    /// A name that runs against the language gets its own direction, so the punctuation
    /// around it stays in place. Nothing is added when both run the same way.
    static func isolated(_ value: String, language: String) -> String {
        guard let isRTL = WritingDirection.ofFirstLetter(in: value), isRTL != AppLocale(rawValue: language).isRTL else { return value }
        return "\u{2068}" + value + "\u{2069}"
    }

    /// A user name with its @. One without letters runs from left to right as well.
    private static func handle(_ name: String, language: String) -> String {
        let isRTL = WritingDirection.ofFirstLetter(in: name) ?? false
        guard isRTL != AppLocale(rawValue: language).isRTL else { return "@" + name }
        return (isRTL ? "\u{2067}@" : "\u{2066}@") + name + "\u{2069}"
    }
}

enum WritingDirection {
    /// True for right to left, nil when the text has no letters.
    static func ofFirstLetter(in text: String) -> Bool? {
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            switch scalar.value {
            case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF: return true
            default: return false
            }
        }
        return nil
    }
}
