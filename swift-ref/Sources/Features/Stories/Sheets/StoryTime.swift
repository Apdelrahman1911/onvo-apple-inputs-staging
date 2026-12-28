import Foundation

/// How long a story still runs: "3 hr", "12 min".
@MainActor
enum StoryTime {
    static func left(until end: Date?, now: Date = .now) -> String {
        let seconds = max(60, end?.timeIntervalSince(now) ?? 0)
        return Duration.seconds(seconds).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated, maximumUnitCount: 1)
                .locale(Locale(identifier: L.shared.locale.rawValue + "@numbers=latn")))
    }
}
