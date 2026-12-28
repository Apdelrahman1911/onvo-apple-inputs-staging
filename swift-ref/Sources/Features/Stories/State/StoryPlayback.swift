import Foundation
import Observation

/// Plays a fixed list of stories: which one is on, how far it is, and what holds it.
///
/// The order never changes while it plays. Liking or seeing a story moves it in the row, and
/// that must not decide what comes next.
@MainActor @Observable
final class StoryPlayback {
    /// Everything that holds the picture. It goes on when the last reason is gone.
    enum Pause: Hashable, CaseIterable {
        /// The button. Only the button takes it back.
        case button
        case hold, drag, menu, sheet, alert, writing, sending
        /// The app is not in front.
        case inactive
        /// The game card manages its invitation in a sheet over the viewer.
        case covered
        case voiceOver
    }

    enum Direction { case forward, back }

    /// One stretch of time without a pause. A new one starts a new timer.
    struct Run: Equatable { fileprivate(set) var number = 0; fileprivate(set) var isOn = false }

    static let length: TimeInterval = 7.6

    let order: [String]
    private(set) var index: Int
    private(set) var direction = Direction.forward
    /// After the last story. The viewer closes.
    private(set) var isOver = false
    private(set) var pauses: Set<Pause> = []
    private(set) var run = Run()
    /// The picture can be seen, or there is none to wait for.
    private(set) var isReady = false
    /// The picture of a neighbour can be seen while the finger still turns to it.
    private var standby: String?
    private var played: TimeInterval = 0
    private var startedAt: TimeInterval?

    @ObservationIgnored private let uptime: () -> TimeInterval
    /// Stories that ended or belong to somebody who was just blocked.
    @ObservationIgnored var skips: (String) -> Bool = { _ in false }
    @ObservationIgnored var isSeen: (String) -> Bool = { _ in false }
    /// Whose story it is. Stories of one person stand next to each other.
    @ObservationIgnored private let person: (String) -> String

    /// - Parameters:
    ///   - person: whose story it is. Without it every story counts as one of somebody else.
    ///   - uptime: a clock that no change of the date can move.
    init(order: [String], start: String, person: @escaping (String) -> String = { $0 },
         uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        let order = order.contains(start) ? order : [start]
        self.order = order
        index = order.firstIndex(of: start) ?? 0
        self.person = person
        self.uptime = uptime
    }

    var current: String { order[index] }
    /// The one after this, and the one after that, for loading their pictures.
    var upcoming: [String] { Array(order[(index + 1)...].filter { !skips($0) }.prefix(2)) }
    var previous: String? { order[..<index].last { !skips($0) } }
    var isPaused: Bool { !pauses.isEmpty }

    /// The stories of the person on screen: one bar for each.
    var series: [String] { series(of: current) }
    var placeInSeries: Int { series.firstIndex(of: current) ?? 0 }

    /// The stories next to this one that are by the same person.
    func series(of story: String) -> [String] {
        guard let index = order.firstIndex(of: story) else { return [] }
        let someone = person(story)
        let from = order[..<index].lastIndex { person($0) != someone }.map { $0 + 1 } ?? 0
        let to = order[index...].firstIndex { person($0) != someone } ?? order.endIndex
        return Array(order[from..<to])
    }

    // MARK: Time

    /// From 0 to 1.
    var progress: Double { min(1, elapsed / Self.length) }
    var remaining: TimeInterval { max(0, Self.length - elapsed) }
    private var elapsed: TimeInterval { played + (startedAt.map { uptime() - $0 } ?? 0) }

    /// The picture is visible or failed. Before that no time passes.
    func ready(_ id: String) {
        guard id == current else { return standby = id }
        guard !isReady else { return }
        isReady = true
        update()
    }

    func set(_ pause: Pause, _ isOn: Bool) {
        guard isOn != pauses.contains(pause) else { return }
        if isOn { pauses.insert(pause) } else { pauses.remove(pause) }
        update()
    }

    private func update() {
        let runs = isReady && pauses.isEmpty && !isOver
        guard runs != (startedAt != nil) else { return }
        if runs {
            startedAt = uptime()
        } else {
            played = elapsed
            startedAt = nil
        }
        run = Run(number: run.number + 1, isOn: runs)
    }

    // MARK: Moving

    func next() {
        guard let next = order.indices.first(where: { $0 > index && !skips(order[$0]) }) else {
            isOver = true
            return update()
        }
        go(to: person(order[next]) == person(current) ? next : start(from: next), .forward)
    }

    /// On the first story it starts again.
    func back() {
        guard let last = order.indices.last(where: { $0 < index && !skips(order[$0]) }) else { return restart(isReady: isReady) }
        go(to: last, .back)
    }

    /// A swipe leaves the person on screen, however many stories are left.
    func nextPerson() {
        guard let next = neighbour(.forward) else {
            isOver = true
            return update()
        }
        go(to: next, .forward)
    }

    /// Before the first person there is nobody, so the story starts again.
    func previousPerson() {
        guard let last = neighbour(.back) else { return restart(isReady: isReady) }
        go(to: last, .back)
    }

    /// The story a swipe leads to. Nil at both ends.
    func person(_ way: Direction) -> String? { neighbour(way).map { order[$0] } }

    private func neighbour(_ way: Direction) -> Int? {
        let someone = person(current)
        switch way {
        case .forward:
            return order.indices.first { $0 > index && person(order[$0]) != someone && !skips(order[$0]) }.map(start(from:))
        case .back:
            guard let last = order.indices.last(where: { $0 < index && person(order[$0]) != someone && !skips(order[$0]) }) else { return nil }
            let them = person(order[last])
            let first = order[...last].lastIndex { person($0) != them }.map { $0 + 1 } ?? 0
            return start(from: order.indices[first...].first { !skips(order[$0]) } ?? last)
        }
    }

    /// Somebody new starts after what was seen already.
    private func start(from first: Int) -> Int {
        let someone = person(order[first])
        let theirs = order.indices[first...].prefix { person(order[$0]) == someone }.filter { !skips(order[$0]) }
        return theirs.first { !isSeen(order[$0]) } ?? first
    }

    private func go(to next: Int, _ way: Direction) {
        direction = way
        index = next
        restart(isReady: standby == current)
        standby = nil
    }

    private func restart(isReady ready: Bool) {
        played = 0
        startedAt = nil
        isReady = ready
        // What belonged to the last picture. A finger, an unsent answer and a closed app stay.
        pauses.remove(.drag)
        run = Run(number: run.number + 1, isOn: false)
        update()
    }
}
