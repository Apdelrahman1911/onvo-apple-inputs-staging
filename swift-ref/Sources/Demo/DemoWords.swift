#if DEBUG
import Foundation

/// The few texts of the demo that are written in Swift. Every other language comes from `words.json`, which
/// `AppStore/posters/content.mjs` puts next to the recorded answers for the pictures of the App Store page.
enum DemoWords {
    static var isArabic: Bool { UserDefaults.standard.string(forKey: "onvo_lang") == "ar" }

    private static let words: [String: String] = {
        guard let file = Bundle.main.url(forResource: "DemoData", withExtension: nil)?.appendingPathComponent("words.json"),
              let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }()

    static func say(_ english: String, _ arabic: String) -> String { words[english] ?? (isArabic ? arabic : english) }
}
#endif
