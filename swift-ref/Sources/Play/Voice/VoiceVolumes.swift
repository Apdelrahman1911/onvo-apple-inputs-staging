import Foundation

/// How loud the player wants to hear certain people, kept on this device by account. The next
/// room gives everybody another seat, the account stays.
struct VoiceVolumes {
    var defaults: UserDefaults = .standard
    /// Who listens. People who share a phone do not share these choices. Nil is a guest.
    var owner: String?

    private static let key = "onvo.play.voiceVolumes"

    subscript(account: String) -> Double? {
        get { all[name(account)] }
        nonmutating set {
            var all = all
            all[name(account)] = newValue
            defaults.set(all, forKey: Self.key)
        }
    }

    private func name(_ account: String) -> String { "\(owner ?? "guest")/\(account)" }

    private var all: [String: Double] { defaults.dictionary(forKey: Self.key) as? [String: Double] ?? [:] }
}
