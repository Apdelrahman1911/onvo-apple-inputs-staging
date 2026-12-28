import Foundation

/// The clock of a session, so that tests decide how time passes.
struct PlayTime: Sendable {
    var now: @Sendable () -> Date
    var sleep: @Sendable (Duration) async throws -> Void

    static let live = PlayTime(now: { Date() }, sleep: { try await Task.sleep(for: $0) })

    /// UTC milliseconds, as the play service writes every deadline.
    static func date(_ milliseconds: Double) -> Date { Date(timeIntervalSince1970: milliseconds / 1000) }
}

extension Date {
    var milliseconds: Double { timeIntervalSince1970 * 1000 }
}
