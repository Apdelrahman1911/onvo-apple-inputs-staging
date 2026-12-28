import UIKit

/// Asks the system for a little time in the background, so that a quick look at another app
/// does not cost the seat in a room. Voice keeps the app running by itself.
@MainActor
final class SeatKeeper {
    private var task = UIBackgroundTaskIdentifier.invalid

    /// The system took the time back. More of it only comes with the next visit to the app.
    private var isSpent = false

    func begin() {
        guard task == .invalid, !isSpent else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "Room seat") { [weak self] in
            MainActor.assumeIsolated {
                self?.isSpent = true
                self?.release()
            }
        }
    }

    func end() {
        isSpent = false
        release()
    }

    private func release() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
