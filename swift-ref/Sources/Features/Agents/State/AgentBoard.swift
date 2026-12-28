import Foundation
import Observation

/// The agents of this login. Keep pending request metadata across screens, never a reusable ticket.
@MainActor @Observable
final class AgentBoard {
    /// How the last wait ended.
    enum Ending: Equatable { case connected(String), expired }

    private(set) var list: LoadState<[AgentAccess]> = .idle
    private(set) var catalog: LoadState<AgentPermissions> = .idle
    private(set) var request: PendingAgentRequest?
    private(set) var ending: Ending?
    /// Counts agents that arrived while somebody waited for one.
    private(set) var arrivals = 0
    /// Until when an app that got the MCP address is expected.
    private(set) var appUntil: Date?
    private(set) var isMaking = false

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let sleep: Sleep
    /// The agents from before the wait.
    @ObservationIgnored private var known: Set<String> = []
    @ObservationIgnored private var hasEnded = false
    /// Links that waited the last time. After a restart of the app the message is gone, but an
    /// agent that uses one of them still arrived.
    @ObservationIgnored private var waiting: Set<String> = []
    /// Answers to questions from before the last change are not shown.
    @ObservationIgnored private var revision = 0

    init(api: OnvoAPI, now: @escaping () -> Date = Date.init, sleep: @escaping Sleep = Pause.real) {
        self.api = api
        self.now = now
        self.sleep = sleep
    }

    private var all: [AgentAccess] { list.value ?? [] }
    var connected: [AgentAccess] { all.filter { $0.isConnected(at: now()) } }
    var pending: [AgentAccess] { all.filter { $0.isPending(at: now()) } }
    var ended: [AgentAccess] { all.filter { $0.channel != .pair && !$0.isConnected(at: now()) } }
    var replacement: PendingAgentRequest? {
        request ?? pending.first.flatMap { PendingAgentRequest($0, now: now()) }
    }
    /// Somebody is about to paste something. The list has to be watched closely.
    var isWaiting: Bool { request != nil || appUntil != nil || !pending.isEmpty }

    // MARK: Loading

    func load() async {
        guard !hasEnded else { return }
        let asked = revision
        list.begin()
        do {
            let rows = try await api.agents.connections()
            guard asked == revision else { return }
            list.finish(.success(rows))
            settle()
        } catch {
            guard asked == revision else { return }
            list.finish(.failure(error))
            // A failed refresh cannot revoke a request, but the local countdown still ends.
            if let request, now() >= request.until {
                self.request = nil
                ending = .expired
            }
            if let appUntil, now() >= appUntil { self.appUntil = nil }
        }
    }

    func loadCatalog() async {
        guard !hasEnded, catalog.value == nil else { return }
        catalog.begin()
        do {
            let permissions = try await api.agents.permissions()
            if !hasEnded { catalog.finish(.success(permissions)) }
        } catch {
            if !hasEnded { catalog.finish(.failure(error)) }
        }
    }

    /// Asks again and again while a screen is looking. Start it anew when `isWaiting` changes.
    func watch() async {
        while !Task.isCancelled && !hasEnded {
            guard (try? await sleep(isWaiting ? .milliseconds(3500) : .seconds(60))) != nil else { return }
            await load()
        }
    }

    private func settle() {
        guard list.value != nil else { return }
        if let arrived = connected.first(where: { $0.id == request?.id }) ?? connected.first(where: { waiting.contains($0.id) || isWaitingFor($0) }) {
            request = nil
            appUntil = nil
            ending = .connected(arrived.id)
            arrivals += 1
        } else if let request, now() >= request.until || !pending.contains(where: { $0.id == request.id }) {
            self.request = nil
            ending = .expired
        }
        if let appUntil, now() >= appUntil { self.appUntil = nil }
        known.formUnion(connected.map(\.id))
        waiting = Set(pending.map(\.id))
    }

    private func isWaitingFor(_ agent: AgentAccess) -> Bool {
        (request != nil || appUntil != nil) && !known.contains(agent.id)
    }

    // MARK: Connecting

    /// Re-copy replaces exactly the pending request, retaining its permissions and agent.
    /// The server serializes replacement with redemption. A conflict must never create a new grant.
    func makeMessage(_ consent: AgentConsent, agentType: AgentType? = nil) async throws -> AgentMessage {
        guard !hasEnded, !isMaking else { throw CancellationError() }
        isMaking = true
        defer { isMaking = false }
        let old = replacement
        let wanted = old?.consent ?? consent
        let type = old == nil ? agentType : old?.agentType
        let asked = revision
        let link: AgentLink
        do {
            link = try await api.agents.createLink(wanted, replacing: old?.id, agentType: type)
        } catch {
            guard asked == revision else { throw CancellationError() }
            if (error as? APIError)?.httpStatus == 409 {
                if let old { remove(old.id) }
                await load()
            }
            throw error
        }
        guard asked == revision, !Task.isCancelled else { throw CancellationError() }
        if let old { remove(old.id) }
        guard let message = AgentMessage(link, now: now()) else {
            throw APIError(httpStatus: 0, rawCode: "invalid_request", message: "")
        }
        revision += 1
        request = PendingAgentRequest(message, consent: wanted, agentType: type)
        known = Set(connected.map(\.id))
        ending = nil
        Task { await load() }
        return message
    }

    /// The MCP address was copied: an app may connect within the next two minutes.
    func expectApp() {
        known = Set(connected.map(\.id))
        appUntil = now().addingTimeInterval(120)
        ending = nil
    }

    func clearEnding() { ending = nil }

    /// The login is over, and the ticket of a waiting link belongs to it.
    func end() {
        hasEnded = true
        revision += 1
        catalog = .idle
        isMaking = false
        request = nil
        appUntil = nil
        ending = nil
        list = .idle
        known = []
        waiting = []
    }

    /// Can upload builds of new games.
    func canBuild(_ agent: AgentAccess) -> Bool { agent.accountWide || agent.scopes.contains("games:stage") }

    /// Nothing is lost when the agent was faster: its access stays, and the list shows it.
    func cancelLink(_ id: String) async throws {
        do {
            try await api.agents.revoke(id, onlyPending: true)
        } catch where (error as? APIError)?.httpStatus == 404 {
            await load()
            if connected.contains(where: { $0.id == id }) { throw APIError(httpStatus: 409, rawCode: "conflict", message: "") }
        }
        remove(id)
    }

    func disconnect(_ id: String) async throws {
        try await removing { try await api.agents.revoke(id) }
        remove(id)
    }

    private func remove(_ id: String) {
        revision += 1
        if request?.id == id { request = nil }
        waiting.remove(id)
        guard let rows = list.value else { return }
        list = .loaded(rows.filter { $0.id != id })
    }
}
