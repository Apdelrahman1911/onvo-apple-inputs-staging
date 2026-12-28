import Foundation

/// Who can use the own message link with the current settings.
enum MessageLinkRule: Equatable {
    case unknown, open
    case limited(by: AppLink.SettingsSection)

    init(_ preferences: AccountPreferences?) {
        guard let preferences else {
            self = .unknown
            return
        }
        if preferences.inbox[.paused] || preferences.inbox[.followingOnly]
            || preferences.inbox[.stopAnonymous] || preferences.inbox[.plusOnly] {
            self = .limited(by: .inbox)
        } else if preferences.safety[.registeredOnly] || preferences.safety[.verifiedOnly]
                    || preferences.questionCountries.mode != .all {
            self = .limited(by: .safety)
        } else {
            self = .open
        }
    }
}
