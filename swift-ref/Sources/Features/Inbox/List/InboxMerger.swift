import Foundation

/// What one paged source has loaded so far.
struct InboxSlice: Sendable {
    enum Health: Sendable { case waiting, ready, failed }

    var entries: [InboxEntry]
    var health = Health.ready
    var hasMore = false
    /// The date of the oldest loaded row, also when a filter hides that row.
    var oldest: Date?
}

/// Turns several lists that load page by page into one.
///
/// The sources end at different dates. A row older than the end of another source waits:
/// that source could still bring something newer, which would push in above the reader.
enum InboxMerger {
    static func rows(_ slices: [InboxSlice]) -> [InboxEntry] {
        let mark = watermark(slices)
        var seen = Set<String>()
        return slices.flatMap(\.entries)
            .filter { $0.date >= mark }
            .sorted(by: InboxEntry.isBefore)
            // A chat that got a message while pages loaded can be in two of them.
            .filter { seen.insert($0.id).inserted }
    }

    /// The sources to read on, so that the list can grow.
    static func lagging(_ slices: [InboxSlice]) -> [Int] {
        let mark = watermark(slices)
        return slices.indices.filter { canGrow(slices[$0]) && (slices[$0].oldest ?? .distantFuture) >= mark }
    }

    /// Nothing older than this can be shown yet.
    static func watermark(_ slices: [InboxSlice]) -> Date {
        slices.filter(canGrow).map { $0.oldest ?? .distantFuture }.max() ?? .distantPast
    }

    /// A source that failed must not hold back the others.
    private static func canGrow(_ slice: InboxSlice) -> Bool { slice.hasMore && slice.health == .ready }
}

/// Keeps the rows still while somebody reads further down.
enum InboxHold {
    /// - Parameters:
    ///   - shown: the rows as they were when the reader left the top.
    ///   - fresh: the rows as they are now.
    /// - Returns: the rows in their old places, with what changed inside them, and whether
    ///   something newer waits at the top.
    static func apply(_ shown: [InboxEntry], fresh: [InboxEntry]) -> (rows: [InboxEntry], hasNews: Bool) {
        guard let end = shown.last?.date else { return (fresh, false) }
        let old = Dictionary(shown.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var hasNews = false
        var rows: [InboxEntry] = []
        for entry in fresh {
            if let before = old[entry.id] {
                if entry.date > before.date { hasNews = true }
                rows.append(entry.date > before.date ? before : entry)
            } else if entry.date <= end {
                rows.append(entry)
            } else {
                hasNews = true
            }
        }
        return (rows.sorted(by: InboxEntry.isBefore), hasNews)
    }
}
