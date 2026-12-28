import Foundation

/// "Later" on the reminder to confirm the mail address counts for a week, for one account on this device.
struct EmailReminder {
    static let pause: TimeInterval = 7 * 24 * 60 * 60
    var defaults: UserDefaults = .standard

    func isDue(account: String, now: Date = Date()) -> Bool {
        guard let last = defaults.object(forKey: key(account)) as? Date else { return true }
        // A clock that was set back must not hide it for years.
        return now.timeIntervalSince(last) >= Self.pause || last > now
    }

    func postpone(account: String, now: Date = Date()) { defaults.set(now, forKey: key(account)) }

    private func key(_ account: String) -> String { "onvo_verify_later." + account }
}
