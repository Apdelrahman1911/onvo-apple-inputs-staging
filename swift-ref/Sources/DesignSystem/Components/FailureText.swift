import Foundation

/// Words for a failed request that say what happened and what to do next.
struct FailureText: Equatable {
    enum Kind: CaseIterable {
        case offline, unreachable, rateLimited, notFound, forbidden, regionBlocked, rules, server, other
    }

    let kind: Kind
    /// The words of the screen itself. Never those of the server: they are English and meant for developers.
    let detail: String?

    init(_ kind: Kind, detail: String? = nil) {
        self.kind = kind
        self.detail = detail
    }

    /// - Parameter isOnline: tells a phone without a connection from a server that does not answer.
    init(_ error: Error, isOnline: Bool) {
        guard let error = error as? APIError else {
            self.init(isOnline ? .other : .offline)
            return
        }
        switch (error.code, error.httpStatus) {
        case (.rateLimited, _), (_, 429): self.init(.rateLimited)
        case (.notFound, _), (_, 404), (_, 410): self.init(.notFound)
        case (.regionBlocked, _), (_, 451): self.init(.regionBlocked)
        case (.forbidden, _): self.init(.forbidden)
        // The word filter of the server.
        case (.validationFailed, _) where error.details?["reason"]?.string == "content_rules": self.init(.rules)
        case (.serviceUnavailable, _), (.internalError, _), (_, 500...): self.init(.server)
        case (_, 0):
            // Nothing arrived, or something arrived that makes no sense.
            if error.rawCode == "decoding_error" { self.init(.server) } else { self.init(isOnline ? .unreachable : .offline) }
        default: self.init(.other)
        }
    }

    /// Trying again can not bring back a page that is gone or closed to this person.
    var canRetry: Bool {
        switch kind {
        case .notFound, .forbidden, .regionBlocked, .rules: false
        default: true
        }
    }

    var art: EmptyArt {
        switch kind {
        case .offline, .unreachable: .offline
        case .notFound: .search
        case .forbidden, .regionBlocked, .rules: .locked
        case .rateLimited: .wait
        case .server, .other: .broken
        }
    }

    @MainActor var title: String { tr("ui.failure.\(key).title") }

    @MainActor var message: String {
        if let detail, !detail.isEmpty { return detail }
        return tr("ui.failure.\(key).message")
    }

    /// One line for a toast.
    @MainActor var short: String {
        if let detail, !detail.isEmpty { return detail }
        return tr("ui.failure.\(key).short")
    }

    private var key: String { String(describing: kind) }
}
