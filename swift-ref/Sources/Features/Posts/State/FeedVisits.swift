import Foundation

/// Which cards of a feed are on screen, and for how long.
///
/// The view reports what it sees. This turns it into one impression per card and the time
/// between arriving and leaving. While something covers the feed no time passes.
@MainActor
final class FeedVisits {
    enum Event: Equatable {
        case impression(String)
        case dwell(String, milliseconds: Int)
    }

    private let report: (Event) -> Void
    private let now: () -> ContinuousClock.Instant
    /// Visible cards, with the start of the visit while the feed is in view.
    private var visible: [String: ContinuousClock.Instant?] = [:]

    /// The feed itself is what the person sees: no sheet, no other tab, app in front.
    var isWatched = false {
        didSet {
            guard isWatched != oldValue else { return }
            for id in visible.keys { isWatched ? begin(id) : end(id) }
        }
    }

    init(now: @escaping () -> ContinuousClock.Instant = { .now }, report: @escaping (Event) -> Void) {
        self.now = now
        self.report = report
    }

    func set(_ id: String, isVisible: Bool) {
        guard isVisible != (visible[id] != nil) else { return }
        if isVisible {
            visible[id] = .some(nil)
            if isWatched { begin(id) }
        } else {
            if isWatched { end(id) }
            visible[id] = nil
        }
    }

    /// A row left the screen. Under another page or tab all rows leave, but the reader comes back
    /// to the same ones, and nothing reports a place that did not change.
    func left(_ id: String) {
        if isWatched { set(id, isVisible: false) }
    }

    /// Forgets rows that were removed while something else was on screen.
    func keep(_ ids: Set<String>) {
        for id in visible.keys where !ids.contains(id) { set(id, isVisible: false) }
    }

    func isVisible(_ id: String) -> Bool { visible[id] != nil }

    private func begin(_ id: String) {
        visible[id] = now()
        report(.impression(id))
    }

    private func end(_ id: String) {
        guard let start = visible[id] ?? nil else { return }
        visible[id] = .some(nil)
        let time = now() - start
        report(.dwell(id, milliseconds: Int(time / .milliseconds(1))))
    }

    /// Half of the card is on screen, or the card fills half of the screen. Without the second
    /// rule a card taller than two screens could never be seen.
    nonisolated static func isSeen(top: CGFloat, height: CGFloat, screen: CGFloat) -> Bool {
        guard height > 0, screen > 0 else { return false }
        let shown = min(top + height, screen) - max(top, 0)
        return shown >= min(height, screen) / 2
    }
}
