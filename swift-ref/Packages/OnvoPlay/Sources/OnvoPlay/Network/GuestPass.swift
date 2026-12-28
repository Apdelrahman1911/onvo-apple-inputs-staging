import Foundation

/// The one guest of this device. The service ties bans to a signed cookie that it sets with
/// every guest grant, so all grants have to show the same one.
///
/// Requests stay without a cookie store. Only a call that asks for a guest grant goes through
/// `present`, and nothing else ever gets to read the value.
public actor GuestPass {
    private struct Pass: Codable {
        let value: String
        /// The service moves this forward with every grant.
        let expires: Date?
    }

    private static let cookie = "onvo_play_guest="

    private let load: @Sendable () -> String?
    private let save: @Sendable (String?) -> Void
    private let now: @Sendable () -> Date
    /// Kept here too. When it can not be saved, every grant until the next start would make another guest.
    private var latest: Pass?
    /// Calls that wait while the first one gets this device its pass. Nil when none is under way.
    private var waiting: [CheckedContinuation<Void, Never>]?

    /// - Parameters:
    ///   - load: reads what `save` was given last. The text is a secret.
    ///   - save: gets nil when there is nothing to keep any more.
    public init(load: @escaping @Sendable () -> String?, save: @escaping @Sendable (String?) -> Void,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.load = load
        self.save = save
        self.now = now
    }

    /// Runs one request for a guest grant and remembers the cookie of its answer.
    /// A refusal can carry one too, for a guest who is suspended.
    /// - Parameter send: gets the `Cookie` header, and returns the `Set-Cookie` header next to its answer.
    public func present<Answer: Sendable>(
        _ send: @Sendable (_ cookie: String?) async throws -> (answer: Answer, setCookie: String?)
    ) async throws -> Answer {
        // Two first requests at the same time would make two guests.
        var pass = current()
        while pass == nil, waiting != nil {
            await withCheckedContinuation { waiting?.append($0) }
            pass = current()
        }
        let isFirst = pass == nil
        if isFirst { waiting = [] }
        defer { if isFirst { admitWaiting() } }

        let (answer, setCookie) = try await send(pass.map { Self.cookie + $0.value })
        if let setCookie { keep(setCookie) }
        return answer
    }

    private func admitWaiting() {
        let calls = waiting ?? []
        waiting = nil
        for call in calls { call.resume() }
    }

    private func current() -> Pass? {
        let pass = latest ?? load().flatMap { try? JSONDecoder().decode(Pass.self, from: Data($0.utf8)) }
        latest = pass.flatMap { isValid($0) ? $0 : nil }
        return latest
    }

    /// Reads the header by hand, because `HTTPCookie` promises `Max-Age` only for an old kind of cookie.
    private func keep(_ header: String) {
        // Foundation joins several cookies with commas. The dates between them have commas too.
        guard let start = header.range(of: #"(^|,\s*)"# + Self.cookie, options: .regularExpression) else { return }
        let rest = header[start.upperBound...]
        let end = rest.range(of: #",\s*[^;,=\s]+="#, options: .regularExpression)?.lowerBound ?? rest.endIndex
        let parts = rest[..<end].split(separator: ";", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        let age = parts.dropFirst().first { $0.lowercased().hasPrefix("max-age=") }.flatMap { Int($0.dropFirst(8)) }
        let pass = Pass(value: parts[0], expires: age.map { now() + TimeInterval($0) })
        // The service takes a cookie back by letting it end at once.
        latest = isValid(pass) ? pass : nil
        let text = latest.flatMap { try? JSONEncoder().encode($0) }
        save(text.map { String(decoding: $0, as: UTF8.self) })
    }

    private func isValid(_ pass: Pass) -> Bool {
        !pass.value.isEmpty && pass.expires.map { $0 > now() } ?? true
    }
}
