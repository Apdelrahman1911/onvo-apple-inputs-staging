import Foundation
import Observation

/// One project page: the saved listing, the edits on this phone, the versions, and the one
/// thing that is running. Writing is in `ProjectModel+Writing.swift`.
@MainActor @Observable
final class ProjectModel {
    enum Phase {
        case loading, ready
        /// Somebody else's game, or none.
        case missing
        case failed(APIError)
    }

    /// What is running. Everything else that writes waits for it.
    enum Work: Equatable {
        case saving
        case pictures(Double)
        case version, link, unlinking, review, removing
        case publishing(Int)
    }

    /// Finished work for a short message.
    enum Notice: Equatable {
        case saved, linkLive(Int), linkRemoved, inReview, approved, changesRequested
        case published(Int), publishedUnheard, removed
        case versionArrived(Int), versionMade(Int), upToDate
    }

    private(set) var phase = Phase.loading
    var project: Project?
    /// Always there once the page is ready, with or without changes.
    var edits: ProjectEdits?
    /// A newer listing that does not agree with the edits. The person decides.
    var conflict: Project?
    var work: Work?
    /// Edits of an earlier visit came back.
    private(set) var isRestored = false

    let builds: PagedList<GameBuild>
    private(set) var agents: [AgentAccess] = []

    /// The Store card, for its numbers.
    private(set) var card: Game?
    private(set) var impact: GameImpact?
    /// The numbers were asked for once. Before that they are on their way, not unavailable.
    private(set) var hasAskedNumbers = false

    /// What an empty name is saved as.
    @ObservationIgnored var untitled: (ListingLanguage) -> String = { _ in "Untitled game" }
    @ObservationIgnored var onNotice: (Notice) -> Void = { _ in }
    /// An open sheet. News wait until it is closed.
    @ObservationIgnored var isInterrupted = false

    @ObservationIgnored let board: ProjectBoard
    @ObservationIgnored let sleep: Sleep
    @ObservationIgnored let upload: PictureUpload
    @ObservationIgnored private let keeping: Debouncer
    @ObservationIgnored private let listener = UUID()
    /// Answers to older questions are dropped.
    @ObservationIgnored private var reads = 0

    typealias PictureUpload = @Sendable (Data, @escaping @Sendable (Double) -> Void) async throws -> String

    let id: String
    var api: OnvoAPI { board.api }

    nonisolated static let buildPage = 12

    init(_ id: String, board: ProjectBoard, sleep: @escaping Sleep = Pause.real, upload: PictureUpload? = nil) {
        self.id = id
        self.board = board
        self.sleep = sleep
        let api = board.api
        self.upload = upload ?? { data, progress in
            let file = try await MediaUploader.upload(data: data, kind: .gameImage, uploads: api.uploads, progress: progress)
            guard let id = file.fileId else { throw MediaUploader.UploadError.malformedResponse }
            return id
        }
        keeping = Debouncer(delay: .milliseconds(500), sleep: sleep)
        builds = PagedList(Self.source(id, api))
        if let known = board.project(id) {
            project = known
            edits = board.edits[id] ?? ProjectEdits(known)
            isRestored = board.edits[id] != nil
            phase = .ready
        }
    }

    private static func source(_ id: String, _ api: OnvoAPI) -> PageSource<GameBuild> {
        .offset(api.client) { offset in
            .get("games/\(id)/builds", query: ["limit": String(buildPage), "offset": String(offset)], cache: true)
        }
    }

    // MARK: Reading

    func load() async {
        board.listen(listener) { [weak self] game in
            guard let self else { return false }
            if game == self.id { Task { await self.reload() } }
            return true
        }
        await board.readEdits()
        if case .failed = phase { phase = .loading }
        if project == nil, let known: GameDraft = await api.client.cached(draftRequest()) { take(Project(known)) }
        await reload()
    }

    /// The listing and the versions. They belong together: one alone may tell the wrong next step.
    func reload() async {
        async let versions: Void = builds.refresh()
        do {
            _ = try await read()
        } catch {
            show(error)
        }
        await versions
    }

    func draftRequest(cache: Bool = true) -> Endpoint { .get("games/\(id)/draft", cache: cache) }

    /// - Parameter cache: false when only the server's own word counts. The cache would answer
    ///   for a server that can not be reached.
    @discardableResult
    func read(cache: Bool = true) async throws -> Project {
        reads += 1
        let mine = reads
        let fresh = Project(try await api.client.request(draftRequest(cache: cache), as: GameDraft.self))
        if mine == reads { take(fresh) }
        return fresh
    }

    private func show(_ error: any Error) {
        guard let error = APIError.shown(error) else { return }
        if [403, 404].contains(error.httpStatus) {
            phase = .missing
            board.forget(id)
        } else if project == nil {
            phase = .failed(error)
        }
    }

    /// Shows what the server has now. Edits stay on top of it, or ask when both sides changed.
    func take(_ fresh: Project) {
        project = fresh
        phase = .ready
        board.apply(fresh)
        if edits == nil, let kept = board.edits[id] { (edits, isRestored) = (kept, true) }
        guard var mine = edits, mine.hasChanges else {
            edits = ProjectEdits(fresh)
            return
        }
        // While saving, the save itself finds out.
        guard work == nil else { return }
        if mine.conflicts(with: fresh) {
            conflict = fresh
        } else {
            mine.move(to: fresh)
            edits = mine
        }
    }

    // MARK: Versions

    var newest: GameBuild? {
        guard let project else { return nil }
        return builds.items.first { $0.version == project.latest }
    }

    /// Any version, also one that the list has not reached yet.
    func build(_ number: Int) async throws -> GameBuild {
        if let known = builds.items.first(where: { $0.version == number }) { return known }
        // Versions count up by one, and the list starts with the newest.
        let offset = max((project?.latest ?? number) - number, 0)
        let page: Page<GameBuild> = try await api.client.request(
            .get("games/\(id)/builds", query: ["limit": "2", "offset": String(offset)], cache: true))
        guard let found = page.items.first(where: { $0.version == number }) else { throw ProjectFailure.missing }
        return found
    }

    /// Nothing is ahead of the newest version.
    var isCurrent: Bool {
        guard let project, project.latest > 0, !hasEdits else { return false }
        return newest.map { $0.manifest == project.listing } ?? (project.isListingChanged == false)
    }

    // MARK: Edits

    var hasEdits: Bool { edits?.hasChanges ?? false }
    var form: ListingForm? { edits?.form }

    /// Every change of a form comes through here, and a moment later to the disk.
    func edit(_ change: (inout ProjectEdits) -> Void) {
        guard work == nil, var next = edits else { return }
        change(&next)
        guard next != edits else { return }
        edits = next
        keeping { [weak self] in await self?.keep() }
    }

    /// Now, because the app goes to the background or a sheet closes.
    func keep() async {
        keeping.cancel()
        if let edits { await board.keep(edits) }
    }

    func discard() async {
        keeping.cancel()
        conflict = nil
        isRestored = false
        if let project { edits = ProjectEdits(project) }
        await board.drop(id)
    }

    /// Puts the newer listing below the edits. The next save sends them on top of it.
    func keepMine() {
        guard let conflict, var mine = edits else { return }
        mine.move(to: conflict)
        edits = mine
        self.conflict = nil
    }

    // MARK: Agent and numbers

    /// Agents that can send versions of this game.
    var deployingAgent: AgentAccess? {
        agents.first { $0.isConnected() && ($0.accountWide || ($0.gameId == id || $0.gameId == nil) && $0.scopes.contains("games:stage")) }
    }

    var isAgentLimited: Bool {
        guard let agent = deployingAgent, !agent.accountWide else { return false }
        return !agent.scopes.contains("games:edit") || !agent.scopes.contains("games:images")
    }

    /// Looks for versions that an agent sent, while somebody looks at the page.
    func watchAgents() async {
        while !Task.isCancelled {
            await askAgents()
            guard (try? await sleep(pauseForAgents)) != nil else { return }
        }
    }

    private var pauseForAgents: Duration {
        if agents.contains(where: { $0.isPending() }) { return .milliseconds(3500) }
        if deployingAgent != nil { return .seconds(8) }
        // An agent may be connected elsewhere at any moment, which matters most for an empty game.
        return .seconds(project?.latest == 0 ? 15 : 60)
    }

    private func askAgents() async {
        guard let found = try? await api.agents.connections(game: id), !Task.isCancelled else { return }
        if agents != found { agents = found }
        guard let project, !hasEdits, work == nil, !isInterrupted else { return }
        var newest = found.compactMap(\.latestVersion).max()
        // An agent for the whole account belongs to no project, so the list tells no version for it.
        if newest == nil, deployingAgent != nil { newest = try? await GameSender(api: api).draft(id).latest }
        guard let newest, newest > project.latest, !hasEdits, work == nil, !isInterrupted, !Task.isCancelled else { return }
        await reload()
        if let now = self.project?.latest, now > project.latest { onNotice(.versionArrived(now)) }
    }

    func watchNumbers() async {
        while !Task.isCancelled {
            await readNumbers()
            guard (try? await sleep(.seconds(30))) != nil else { return }
        }
    }

    func readNumbers() async {
        guard let project, project.live != nil || project.link != nil else { return }
        async let people = try? api.build.impact(project.id)
        if project.live != nil, let fresh = try? await api.games.card(project.id, cache: false) { card = fresh }
        let now = await people
        // The page was left. That says nothing about the numbers.
        guard !Task.isCancelled else { return }
        // Without an answer the last number would be a guess.
        impact = now
        hasAskedNumbers = true
    }

    /// Asked by the person. Says so when nothing is new.
    func refreshVersions() async {
        let before = project?.latest
        await reload()
        guard let before, let now = project?.latest else { return }
        onNotice(now > before ? .versionArrived(now) : .upToDate)
    }
}
