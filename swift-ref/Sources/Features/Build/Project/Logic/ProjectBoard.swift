import Foundation
import Observation

/// The own games of one login. The list, open project pages and an import share it, so a change
/// in one place is right everywhere.
@MainActor @Observable
final class ProjectBoard {
    enum Phase {
        case idle, loading, loaded
        /// There is nothing to show. A failed refresh is in `refreshError` instead.
        case failed(APIError)
    }

    /// Newest change first.
    private(set) var projects: [Project] = []
    private(set) var phase = Phase.idle
    /// All pages are here, so the counts are right.
    private(set) var isComplete = false
    private(set) var refreshError: APIError?
    /// Edits that wait on this phone.
    private(set) var edits: [String: ProjectEdits] = [:]

    /// The first page is here, and nobody made a game yet.
    var hasNothing: Bool {
        if case .loaded = phase { projects.isEmpty } else { false }
    }

    @ObservationIgnored let api: OnvoAPI
    @ObservationIgnored let store: EditStore
    @ObservationIgnored let account: String?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var loadedAt: Date?
    /// Changes made here while a page was on its way. Its older rows must not undo them.
    @ObservationIgnored private var changes: [String: Project?] = [:]
    /// Read on their own by a project page or an import.
    @ObservationIgnored private var applied: Set<String> = []
    @ObservationIgnored private var hasReadEdits = false
    @ObservationIgnored private var hasReadCache = false
    @ObservationIgnored private var listeners: [UUID: (String) -> Bool] = [:]

    static let pageSize = 50

    init(api: OnvoAPI, account: String?, store: EditStore? = nil) {
        self.api = api
        self.account = account
        self.store = store ?? EditStore(account: account)
    }

    // MARK: Loading

    private static func page(_ offset: Int) -> Endpoint {
        .get("games/mine", query: ["limit": String(pageSize), "offset": String(offset)], cache: true)
    }

    /// On every appearance. Asks again only after a while.
    func load(now: Date = Date()) async {
        await readEdits()
        if case .loaded = phase, refreshError == nil, let loadedAt, now.timeIntervalSince(loadedAt) < 15 { return }
        await refresh()
    }

    func refresh() async {
        if let loading { return await loading.value }
        let task = Task {
            await read()
            // Cleared here: whoever waited may go on first, and must be able to ask again.
            loading = nil
        }
        loading = task
        await task.value
    }

    private func read() async {
        if projects.isEmpty { phase = .loading }
        await showKnown()
        changes = [:]
        var found: [Project] = [], ids: Set<String> = [], offset = 0
        let isFirst = loadedAt == nil
        do {
            while true {
                let page: Page<Readable<GameDraft>> = try await api.client.request(Self.page(offset))
                offset += page.items.count
                // A game that was saved between two pages comes twice.
                found += page.items.compactMap(\.value).map(Project.init).filter { ids.insert($0.id).inserted }
                let isLast = !page.hasMore || page.items.isEmpty
                if isFirst || isLast { show(found) }
                if isLast { break }
            }
            isComplete = true
            refreshError = nil
            loadedAt = Date()
        } catch {
            guard let error = APIError.shown(error) else {
                if projects.isEmpty { phase = .idle }
                return
            }
            if projects.isEmpty { phase = .failed(error) } else { refreshError = error }
        }
    }

    /// The list of last time, once. A project page that was opened first is already here and newer.
    private func showKnown() async {
        guard loadedAt == nil, !hasReadCache else { return }
        hasReadCache = true
        guard let known = await api.client.cached(Self.page(0), as: Page<Readable<GameDraft>>.self) else { return }
        let rows = known.items.compactMap(\.value).map(Project.init).filter { project($0.id) == nil && !changes.keys.contains($0.id) }
        guard !rows.isEmpty else { return }
        projects += rows
        phase = .loaded
    }

    private func show(_ rows: [Project]) {
        var rows = rows
        for (id, change) in changes {
            rows.removeAll { $0.id == id }
            if let change { rows.insert(change, at: 0) }
        }
        // Without a connection the answer is the list of last time. What was read since is newer.
        for known in projects where !changes.keys.contains(known.id) {
            if let index = rows.firstIndex(where: { $0.id == known.id }) {
                if rows[index].updatedAt < known.updatedAt { rows[index] = known }
            } else if applied.contains(known.id) {
                rows.append(known)
            }
        }
        rows = rows.enumerated().sorted { ($1.element.updatedAt, $0.offset) < ($0.element.updatedAt, $1.offset) }.map(\.element)
        if projects != rows { projects = rows }
        phase = .loaded
    }

    // MARK: Changes

    func project(_ id: String) -> Project? { projects.first { $0.id == id } }

    /// Something newer about one game, from its page or an import.
    func apply(_ project: Project) {
        changes[project.id] = .some(project)
        applied.insert(project.id)
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            guard projects[index] != project else { return }
            let isNewer = projects[index].updatedAt != project.updatedAt
            projects.remove(at: index)
            projects.insert(project, at: isNewer ? 0 : index)
        } else {
            projects.insert(project, at: 0)
        }
        phase = .loaded
    }

    /// The server does not know the game any more.
    func forget(_ id: String) {
        changes[id] = .some(nil)
        applied.remove(id)
        projects.removeAll { $0.id == id }
    }

    /// A version arrived from outside of the project page. Its page and the list read it again.
    func uploaded(_ build: GameBuild) {
        listeners = listeners.filter { $0.value(build.game) }
        Task {
            if let draft: GameDraft = try? await api.client.request(.get("games/\(build.game)/draft")) { apply(Project(draft)) }
        }
    }

    /// - Parameter action: false when nobody is there any more.
    func listen(_ id: UUID, _ action: @escaping (String) -> Bool) { listeners[id] = action }

    // MARK: Edits on this phone

    func readEdits() async {
        // Without knowing who this is, every folder looks like somebody else's.
        guard !hasReadEdits, account != nil else { return }
        hasReadEdits = true
        await store.adoptUnowned()
        await store.removeOtherAccounts()
        for kept in await store.all() where edits[kept.id] == nil { edits[kept.id] = kept }
    }

    /// Keeps edits, or lets them go when nothing is left of them.
    func keep(_ value: ProjectEdits) async {
        guard value.hasChanges else {
            edits[value.id] = nil
            return await store.forget(value.id)
        }
        edits[value.id] = value
        try? await store.save(value)
    }

    func drop(_ id: String) async {
        edits[id] = nil
        await store.remove(id)
    }
}
