import Foundation

enum ImageError: Error, Equatable {
    /// The server answered, but not with a picture.
    case status(Int)
    /// The bytes are not an image iOS can draw.
    case unreadable
    /// The address failed a moment ago and is resting.
    case resting
}

/// Remembers addresses that failed, so a broken picture is not requested again with every
/// scroll. Passing problems rest for seconds, missing files for minutes.
final class ImageFailures: @unchecked Sendable {
    private struct Entry {
        let isPassing: Bool
        let count: Int
        let retryAt: Date
    }

    private static let restForMissing: TimeInterval = 10 * 60
    private static let restsForPassing: [TimeInterval] = [4, 15, 60]

    private let lock = NSLock()
    private var entries: [URL: Entry] = [:]

    func isResting(_ url: URL, now: Date = Date()) -> Bool {
        lock.withLock { entries[url].map { now < $0.retryAt } ?? false }
    }

    func record(_ error: Error, for url: URL, now: Date = Date()) {
        guard let isPassing = Self.isPassing(error) else { return }
        lock.withLock {
            if entries.count > 500 { entries = entries.filter { now < $0.value.retryAt } }
            let count = (entries[url]?.count ?? 0) + 1
            let rest = isPassing ? Self.restsForPassing[min(count, Self.restsForPassing.count) - 1] : Self.restForMissing
            entries[url] = Entry(isPassing: isPassing, count: count, retryAt: now.addingTimeInterval(rest))
        }
    }

    func forget(_ url: URL) {
        lock.withLock { entries[url] = nil }
    }

    /// How long a view that stays on screen waits before it asks again. Nil when it should give up.
    func retryDelay(for url: URL, now: Date = Date()) -> TimeInterval? {
        lock.withLock {
            guard let entry = entries[url], entry.isPassing, entry.count < Self.restsForPassing.count else { return nil }
            return max(0, entry.retryAt.timeIntervalSince(now))
        }
    }

    /// Whether asking again soon can help. Nil for errors that say nothing about the picture:
    /// a cancelled load or a missing connection.
    static func isPassing(_ error: Error) -> Bool? {
        switch error {
        case ImageError.status(let code): return code == 408 || code == 429 || code >= 500
        case ImageError.unreadable: return false
        case ImageError.resting, is CancellationError: return nil
        case let error as URLError:
            switch error.code {
            case .cancelled, .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff: return nil
            case .badURL, .unsupportedURL, .appTransportSecurityRequiresSecureConnection: return false
            default: return true
            }
        default: return true
        }
    }
}
