import Foundation
import OnvoPlay

/// Keeps the player's choices for each game on this device.
struct PlaySettingsStore {
    var defaults: UserDefaults = .standard

    private func key(_ game: String) -> String { "onvo.play.settings." + game }

    func load(for game: String) -> PlaySettings {
        guard let data = defaults.data(forKey: key(game)),
              let settings = try? JSONDecoder().decode(PlaySettings.self, from: data) else { return PlaySettings() }
        return settings
    }

    func save(_ settings: PlaySettings, for game: String) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key(game))
    }
}

/// The quality switches a game can offer. The game only picks from them; names, legal
/// values and defaults belong to ONVO, so they are the same in every game.
enum GraphicsOption: String, CaseIterable {
    case resolution, reflections, rain, fps

    /// The first one is the default.
    var values: [GraphicsValue] {
        switch self {
        case .resolution: ["auto", "low", "balanced", "high"]
        case .reflections: ["auto", "on", "off"]
        case .rain: [true, false]
        case .fps: [false, true]
        }
    }

    func value(in settings: PlaySettings) -> GraphicsValue {
        settings.graphics[rawValue].flatMap { values.contains($0) ? $0 : nil } ?? values[0]
    }

    /// The known options among the names a game sent, in the order they are shown.
    static func offered(_ names: [String]) -> [GraphicsOption] {
        allCases.filter { names.contains($0.rawValue) }
    }
}
