import Foundation
import Observation

/// Give a game brief to a connected agent, or create one scoped, single-use request.
@MainActor
@Observable
final class HandoffModel {
    enum State {
        case loading
        case failed(APIError)
        /// Nobody can build this game yet.
        case ready
        case waiting(until: Date)
        case expired
        case connected(AgentAccess)
    }

    let briefing: AgentBriefing
    var agentType: AgentType?
    private(set) var state = State.loading
    private(set) var isWorking = false
    private(set) var problem: String?
    /// An agent is connected, but not for this game.
    private(set) var hasOtherAgent = false
    /// The version that an agent sent while the sheet was open.
    private(set) var arrived: Int?

    @ObservationIgnored private let api: AgentsAPI
    @ObservationIgnored private let web: URL
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private var scopes: [String] = []
    @ObservationIgnored private var issuedID: String?
    private(set) var request: PendingAgentRequest?
    private(set) var briefDelivered = false
    @ObservationIgnored private var versions: VersionWatch

    init(briefing: AgentBriefing, api: OnvoAPI, web: URL = OnvoConfig.webBaseURL, sleep: @escaping Sleep = Pause.real) {
        self.briefing = briefing
        self.api = api.agents
        versions = VersionWatch(game: briefing.game, api: api)
        self.web = web
        self.sleep = sleep
    }

    func load() async {
        if case .failed = state { state = .loading }
        do {
            async let permissions = api.permissions()
            let connections = try await api.connections()
            // Without the list of the server the known one is used.
            scopes = briefing.scopes(from: (try? await permissions)?.templates["build"] ?? [])
            take(connections)
            if case .loading = state { state = .ready }
        } catch {
            if let error = APIError.shown(error) { state = .failed(error) }
        }
    }

    /// Runs as long as the sheet is open. First for the agent, then for what it makes.
    func watch() async {
        await refreshRequest()
        await lookForVersion()
        while !Task.isCancelled {
            guard (try? await sleep(.milliseconds(3500))) != nil else { return }
            switch state {
            case .waiting: await refreshRequest()
            case .connected: await lookForVersion()
            default: break
            }
        }
    }

    private func refreshRequest() async {
        guard let current = request, !isWorking else { return }
        let rows = try? await api.connections()
        guard !Task.isCancelled, !isWorking, request?.id == current.id else { return }
        if let rows { take(rows) }
        if request?.id == current.id, current.until <= Date() {
            request = nil
            state = .expired
        }
    }

    private func lookForVersion() async {
        var watch = versions
        let news = await watch.look()
        guard !Task.isCancelled else { return }
        versions = watch
        if let news { arrived = news }
    }

    private func take(_ connections: [AgentAccess]) {
        let mine = connections.first { $0.id == issuedID && briefing.canBuild($0) }
        hasOtherAgent = connections.contains { $0.isConnected() }
        if let access = mine ?? connections.first(where: { briefing.canBuild($0) }) {
            briefDelivered = mine != nil
            state = .connected(access)
            request = nil
        } else if let current = request {
            if !connections.contains(where: { $0.id == current.id && $0.isPending() }) {
                request = nil
                state = .expired
            }
        } else if let pending = connections.first(where: {
            $0.isPending() && !$0.accountWide && $0.gameId == briefing.game && Set($0.scopes) == Set(scopes)
        }), let previous = PendingAgentRequest(pending, now: Date()) {
            // Reopening the sheet must not create parallel requests or adopt a wider grant.
            request = previous
            state = .waiting(until: previous.until)
        }
    }

    // MARK: Text

    private func text(_ lines: [AgentBriefing.Line]) -> String {
        lines.map { $0.key.isEmpty ? $0.values["text"] ?? "" : tr($0.key, $0.values) }.joined(separator: "\n\n")
    }

    /// What a connected agent gets. There is no key in it.
    var instructions: String {
        if case .connected(let access) = state {
            return text(briefing.lines(scopes: Set(access.scopes), isAccountWide: access.accountWide, web: web))
        }
        return text(briefing.lines(scopes: Set(scopes), isAccountWide: false, web: web, includeConnection: false))
    }

    /// Replacing the exact request is atomic with redemption. A conflict only refreshes the list.
    func message() async -> AgentMessage? {
        guard !isWorking else { return nil }
        switch state {
        case .ready, .waiting, .expired: break
        case .loading, .failed, .connected: return nil
        }
        let old = request
        let consent = old?.consent ?? .custom(scopes: scopes, game: briefing.game)
        let type = old == nil ? agentType : old?.agentType
        isWorking = true
        problem = nil
        defer { isWorking = false }
        do {
            let next = try await api.createLink(consent, replacing: old?.id, agentType: type)
            guard !Task.isCancelled else { return nil }
            guard let message = AgentMessage(next, now: Date(), brief: instructions) else {
                request = nil
                state = .expired
                return nil
            }
            request = PendingAgentRequest(message, consent: consent, agentType: type)
            issuedID = message.link
            state = .waiting(until: message.until)
            return message
        } catch {
            guard let error = APIError.shown(error) else { return nil }
            guard error.httpStatus == 409, old != nil else {
                problem = Self.textKey(for: error)
                return nil
            }
            // The old link was used or removed in the meantime.
            problem = "agents.connect.changed"
            request = nil
            state = .ready
            await load()
            return nil
        }
    }

    func cancelLink() async {
        guard let request, !isWorking else { return }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        do {
            try await api.revoke(request.id, onlyPending: true)
            self.request = nil
            state = .ready
        } catch {
            guard let error = APIError.shown(error) else { return }
            if error.httpStatus == 404 || error.httpStatus == 409 {
                // An agent was faster, or the link is over.
                problem = "agents.connect.changed"
                self.request = nil
                state = .ready
                await load()
            } else {
                problem = Self.textKey(for: error)
            }
        }
    }

    static func textKey(for error: APIError) -> String {
        switch error.httpStatus {
        case 0: "agents.error.network"
        case 401, 403: "agents.error.denied"
        case 409: "agents.error.full"
        case 429: "agents.error.limited"
        case 503: "agents.error.unavailable"
        default: "studio.error.server"
        }
    }
}
