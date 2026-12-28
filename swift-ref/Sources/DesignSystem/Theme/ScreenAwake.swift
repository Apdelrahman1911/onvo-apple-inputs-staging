import UIKit

/// Keeps the screen on while somebody has a reason. The system only has one switch, and a story
/// that closes because a game opened must not turn it off for the game.
@MainActor
enum ScreenAwake {
    enum Reason { case game, story, upload }

    private static var reasons: Set<Reason> = []

    static func set(_ reason: Reason, _ isOn: Bool) {
        if isOn { reasons.insert(reason) } else { reasons.remove(reason) }
        UIApplication.shared.isIdleTimerDisabled = !reasons.isEmpty
    }
}
