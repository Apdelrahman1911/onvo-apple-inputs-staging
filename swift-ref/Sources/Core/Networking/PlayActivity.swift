import Foundation

/// One observed game release. The game never sees the visitor ID, login or lease.
/// Network requests run independently of downloads, room admission and input.
@MainActor
final class PlayActivity {
    enum Failure: String { case network, archive, runtime, timeout, unknown }

    /// One visible detail page owns this marker. Loading a card or a game
    /// archive never creates an open, and refreshing the page cannot repeat it.
    @MainActor
    final class Listing {
        private var recorded = false

        func open(client: APIClient, game: String, version: Int, signedIn: Bool,
                  defaults: UserDefaults = .standard) async {
            guard !recorded, GameID.isValid(game), version > 0 else { return }
            let identity = await client.tokenProvider?.credentials()
            guard !recorded, !Task.isCancelled, signedIn == (identity?.access != nil) else { return }
            recorded = true
            let activity = PlayActivity(client: client, game: game, version: version,
                                        login: signedIn ? identity?.epoch.uuidString : nil,
                                        room: false, defaults: defaults)
            await activity.send(activity.observation("game.open")).value
        }
    }

    private struct Observation: Encodable {
        let kind: String
        let session: String
        let guest: String?
        let version: Int
        let source: String
        let platform: String?
        let loadMs: Int?
        let failure: String?
        let multiplayer: Bool?
    }
    private struct Renewal: Encodable { let lease: String; let guest: String? }
    private struct Pulse: Encodable {
        let lease: String
        let seconds: Int?
        let totalSeconds: Int?
        let multiplayer: Bool
    }
    private struct Receipt: Decodable {
        let lease: String?
        let pulseSeconds: Int?
        let acknowledgedSeconds: Int?
        let paused: Bool?
    }

    private let client: APIClient
    private let login: String?
    private let guest: String?
    private let session = UUID().uuidString.lowercased()
    private let path: String
    private let version: Int
    private let source: String
    private let now: () -> TimeInterval
    private let began: TimeInterval
    private var readyMs: Int?
    private var ended = false
    private var paused = false
    private var foreground = false
    private var multiplayer = false
    private var last: TimeInterval = 0
    private var inputAt: TimeInterval = 0
    private var elapsed: TimeInterval = 0
    private var acknowledged = 0
    private var interval = 20
    private var pendingSeconds: Int?
    private var lease: String?
    private var legacy = false
    private var renewAt: TimeInterval = 0
    private var retryAt: TimeInterval = 0
    private var flushPending = false
    private var timer: Task<Void, Never>?
    private(set) var delivery: Task<Void, Never>?

    init(client: APIClient, game: String, version: Int, login: String?, room: Bool,
         defaults: UserDefaults = .standard, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.client = client
        self.login = login
        self.version = version
        self.now = now
        self.began = now()
        self.path = "games/\(game)/activity"
        self.source = game.hasPrefix("link_") ? "link" : room ? "room" : "unknown"
        if login == nil {
            let key = "onvo.activity.guest"
            if let value = defaults.string(forKey: key), UUID(uuidString: value) != nil {
                guest = value
            } else {
                guest = UUID().uuidString.lowercased()
                defaults.set(guest, forKey: key)
            }
        } else {
            guest = nil
        }
    }

    private var auth: Endpoint.Auth { login == nil ? .none : .user }
    private var loadMs: Int { Int(min(600, max(0, now() - began)) * 1000) }
    private func observation(_ kind: String, failure: Failure? = nil, legacy: Bool = false) -> Endpoint {
        let start = kind == "game.start"
        let body = Observation(kind: kind, session: session, guest: guest, version: version,
                               source: legacy && source == "unknown" ? "direct" : source,
                               platform: legacy ? nil : "ios",
                               loadMs: legacy ? nil : start ? readyMs : failure == nil ? nil : loadMs,
                               failure: failure?.rawValue, multiplayer: start ? multiplayer : nil)
        return .post(path, body: body, auth: auth)
    }

    @discardableResult
    private func send(_ endpoint: Endpoint) -> Task<Void, Never> {
        Task { [client, login] in
            let _: Receipt? = try? await client.playObservation(endpoint, login: login)
        }
    }

    @discardableResult
    func attempt() -> Task<Void, Never> { send(observation("game.attempt")) }

    func ready() {
        guard readyMs == nil, !ended else { return }
        readyMs = loadMs
        inputAt = now()
        schedule()
    }

    /// Only the isolated host updates this timestamp. No gesture data leaves the device.
    func input() {
        guard foreground, !paused, !ended else { return }
        let current = now()
        // Account for the previous deadline before extending it. A touch
        // after a long idle period cannot credit the preceding partial tick.
        if current >= inputAt + 90, sample(at: current) { schedule(final: true) }
        inputAt = current
    }

    func presence(interactive: Bool, room: Bool) {
        guard !ended else { return }
        multiplayer = room
        let visible = interactive && readyMs != nil && !paused
        guard visible != foreground else { return }
        _ = sample(at: now())
        foreground = visible
        timer?.cancel()
        timer = nil
        if visible {
            timer = Task { [weak self] in
                while (try? await Task.sleep(for: .seconds(1))) != nil {
                    guard let self, !Task.isCancelled, !self.paused else { return }
                    self.tick()
                }
            }
        } else {
            schedule(final: true)
        }
    }

    private func sample(at current: TimeInterval) -> Bool {
        let deadline = inputAt + 90
        let reachedIdle = foreground && last < deadline && current >= deadline
        // A stalled host can miss the normal background transition.
        // Do not infer play during an unobserved gap.
        if foreground, current - last <= 5 {
            elapsed += max(0, min(1.5, current - last, deadline - last))
        }
        last = current
        return reachedIdle
    }

    func tick() {
        guard foreground, !ended, !paused else { return }
        let reachedIdle = sample(at: now())
        if reachedIdle || lease == nil || Int(elapsed) - acknowledged >= interval { schedule(final: reachedIdle) }
    }

    @discardableResult
    func finish(failure: Failure? = nil) -> Task<Void, Never>? {
        guard !ended else { return nil }
        presence(interactive: false, room: multiplayer)
        ended = true
        if let failure { return send(observation("game.error", failure: failure)) }
        if readyMs == nil { return send(observation("game.cancel")) }
        return delivery
    }

    private func schedule(final: Bool = false) {
        guard !paused, readyMs != nil, final || now() >= retryAt else { return }
        if delivery != nil {
            flushPending = flushPending || final
            return
        }
        delivery = Task {
            defer {
                delivery = nil
                if flushPending {
                    flushPending = false
                    schedule(final: true)
                }
            }
            do {
                try await report()
                retryAt = Int(elapsed) - acknowledged >= interval ? now() + Double(interval) : 0
            } catch is CancellationError {
                paused = true
            } catch {
                if (error as? APIError)?.httpStatus == 401 { renewAt = 0 }
                retryAt = now() + 15
            }
        }
    }

    private func report() async throws {
        if lease == nil || now() >= renewAt {
            let answer: Receipt
            if let lease, !legacy {
                let body = Renewal(lease: lease, guest: guest)
                answer = try await client.playObservation(.post(path + "/renew", body: body, auth: auth), login: login)
            } else {
                do {
                    answer = try await client.playObservation(observation("game.start", legacy: legacy), login: login)
                } catch let error as APIError where error.httpStatus == 422 {
                    // Older validators refuse the new fields before writing anything.
                    answer = try await client.playObservation(observation("game.start", legacy: true), login: login)
                }
            }
            guard answer.paused != true, let key = answer.lease else { return paused = true }
            lease = key
            legacy = answer.acknowledgedSeconds == nil
            interval = answer.pulseSeconds == 60 ? 60 : 20
            pendingSeconds = nil
            renewAt = now() + 540
            acknowledged = max(acknowledged, answer.acknowledgedSeconds ?? 0)
        }

        let total = Int(elapsed)
        guard let lease, total > acknowledged else { return }
        if interval == 20, pendingSeconds == nil { pendingSeconds = min(30, total - acknowledged) }
        let body = Pulse(lease: lease, seconds: pendingSeconds, totalSeconds: interval == 60 ? total : nil,
                         multiplayer: multiplayer)
        let answer: Receipt = try await client.playObservation(.post("games/activity/active", body: body, auth: .none),
                                                               login: nil)
        guard answer.paused != true, let key = answer.lease else { return paused = true }
        self.lease = key
        if let confirmed = answer.acknowledgedSeconds {
            acknowledged = max(acknowledged, confirmed)
        } else if let pendingSeconds {
            acknowledged += pendingSeconds
        } else {
            paused = true
        }
        pendingSeconds = nil
    }
}
