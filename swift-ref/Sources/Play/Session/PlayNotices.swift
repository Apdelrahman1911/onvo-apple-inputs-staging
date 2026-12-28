import Foundation
import Observation

/// The short messages inside the player: one at a time, and each for a moment.
@MainActor @Observable
final class PlayNotices {
    private(set) var current: PlayNotice?

    /// Waits until a message with a button is gone.
    @ObservationIgnored private var next: PlayNotice?
    /// Nobody has read this one yet, because the player was outside the app.
    @ObservationIgnored private var missed: PlayNotice?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private let time: PlayTime

    init(time: PlayTime = .live) {
        self.time = time
    }

    /// Takes the place of whatever is there. Nil clears it, and what waits behind it.
    func show(_ notice: PlayNotice?) {
        timer?.cancel()
        next = nil
        current = notice
        guard let notice else { return }
        timer = Task { [weak self, time] in
            guard (try? await time.sleep(notice.stay)) != nil, !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    /// For news that can wait. It does not take a button away that is about to be tapped.
    func offer(_ notice: PlayNotice) {
        if current?.action == nil { show(notice) } else { next = notice }
    }

    /// The message was read or answered. The one behind it follows.
    func dismiss() { show(next) }

    func keepForReturn(_ notice: PlayNotice) { missed = notice }

    /// What happened outside the app, once.
    func takeMissed() -> PlayNotice? {
        defer { missed = nil }
        return missed
    }

    func stop() {
        missed = nil
        show(nil)
    }
}
