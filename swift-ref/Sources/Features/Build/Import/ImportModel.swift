import Foundation
import Observation

/// From a file to a private build. The files stay here until the server has them.
@MainActor
@Observable
final class ImportModel {
    enum Files: Equatable {
        case none
        case checking(String)
        case ready(ImportedGame)
        case refused(ImportProblem, String)
    }

    enum Target {
        case newGame
        case project(GameDraft)
    }

    /// What happens right now, in this order.
    enum Work: Equatable { case saving, creating, delivering }

    private(set) var files = Files.none
    private(set) var work: Work?
    private(set) var problem: String?
    private(set) var done: GameDelivery.Done?
    /// The way of the checked files to the server, with how far they are.
    private(set) var delivery: GameDelivery?
    var title: String
    var target: Target { didSet { problem = nil } }

    /// What this server takes. Until it is known, what current servers take.
    var limits: GameLimits.Build { takesArchives == false ? .request : .archive }
    private var takesArchives = ImportModel.known

    /// A server that took archives once does not go back. An older one may be replaced while the
    /// app runs, so that answer is not kept.
    private static var known: Bool?

    /// Saves unsaved edits first, because a build takes the listing as it is on the server.
    @ObservationIgnored let save: (() async throws -> GameDraft)?
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let language: String
    @ObservationIgnored private var hasOwnTitle = false
    /// Made once, so that a second try can not make a second game.
    @ObservationIgnored private var newID: String?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var time: PublishTime?

    init(target: Target, title: String = "", api: OnvoAPI, save: (() async throws -> GameDraft)? = nil,
         language: String? = nil) {
        self.target = target
        self.title = title
        hasOwnTitle = !title.isEmpty
        self.save = save
        self.api = api
        self.language = language ?? L.shared.locale.rawValue
    }

    var game: ImportedGame? {
        if case .ready(let game) = files { return game }
        return nil
    }
    var isBusy: Bool { work != nil }
    /// Waits for the network, and could be told to try now.
    var isResting: Bool { work == .delivering && delivery?.rest != nil }
    var isNew: Bool {
        if case .newGame = target { return true }
        return false
    }

    /// Finds out how much this server takes, before somebody picks something too large.
    func prepare() async {
        Task.detached(priority: .utility) { ImportFolder.clean() }
        await askServer()
    }

    private func askServer() async {
        guard takesArchives == nil, let answer = await api.build.takesArchives() else { return }
        learn(answer)
    }

    private func learn(_ answer: Bool) {
        takesArchives = answer
        if answer { Self.known = true }
        guard !isBusy, let game else { return }
        do { try game.check(limits) } catch { refuse(game, error) }
    }

    // MARK: Files

    func read(_ url: URL) {
        guard !isBusy else { return }
        forgetFiles()
        let name = url.lastPathComponent
        files = .checking(name)
        reading = Task {
            defer { GameFiles.discard(url) }
            do {
                let game = try await GameFiles.read(url, limits: limits)
                guard !Task.isCancelled else { return }
                // The server may have answered in the meantime.
                try game.check(limits)
                files = .ready(game)
                if !hasOwnTitle { title = GameImport.suggestedTitle(for: name) }
            } catch {
                guard !Task.isCancelled else { return }
                files = .refused(error as? ImportProblem ?? .access, name)
            }
        }
    }

    func refuse() { files = .refused(.access, "") }

    func rename(_ text: String) {
        hasOwnTitle = true
        title = text
    }

    func clear() {
        guard !isBusy else { return }
        forgetFiles()
        files = .none
    }

    private func forgetFiles() {
        reading?.cancel()
        delivery = nil
        problem = nil
    }

    /// Files that can not go to this server. Another try would end the same way.
    private func refuse(_ game: ImportedGame, _ error: any Error) {
        forgetFiles()
        files = .refused(error as? ImportProblem ?? .access, game.fileName)
    }

    // MARK: Sending

    func send() {
        guard let game, !isBusy, done == nil else { return }
        problem = nil
        work = save != nil ? .saving : isNew ? .creating : .delivering
        time = PublishTime()
        sending = Task {
            defer {
                time?.end()
                time = nil
                work = nil
            }
            do {
                // Before a draft is made for files that the server would refuse.
                await askServer()
                try game.check(limits)
                let project = try await project()
                try Task.checkCancellation()
                work = .delivering
                let delivery = delivery ?? GameDelivery(game, api: api, takesArchives: takesArchives)
                self.delivery = delivery
                defer { if let answer = delivery.takesArchives { takesArchives = answer } }
                done = try await delivery.send(to: project)
                if delivery.takesArchives == true { Self.known = true }
            } catch let error as ImportProblem where [.tooLarge, .tooLargeNow, .scriptTooLarge, .request].contains(error) {
                refuse(game, error)
            } catch {
                // Stopped by hand. The delivery stays: what was sent may have arrived.
                guard !(error is CancellationError), !Task.isCancelled else { return }
                problem = StudioProblem.textKey(for: error)
            }
        }
    }

    /// The network is back, or somebody does not want to wait.
    func goOn() { delivery?.wake() }

    /// The app was away, perhaps because the phone was locked.
    func cameBack() {
        guard isBusy else { return }
        // The system gives a little time again for the next time the app is left.
        time?.end()
        time = PublishTime()
        goOn()
    }

    func stop() {
        sending?.cancel()
        reading?.cancel()
    }

    /// The project that gets the files. A new draft is kept even when the upload fails.
    private func project() async throws -> String {
        switch target {
        case .project(let project):
            guard let save else { return project.id }
            work = .saving
            return try await save().id
        case .newGame:
            work = .creating
            let id = newID ?? GameID.new(title: title)
            newID = id
            let name = title.trimmed(to: GameLimits.title)
            let listing = GameManifest(title: name.isEmpty ? tr("studio.new.untitled") : name, category: .adventure, language: language)
            let draft = try await GameSender(api: api).create(NewGame(listing, id: id))
            target = .project(draft)
            return draft.id
        }
    }
}
