import Foundation

/// Everything that changes a project on the server. One thing runs at a time. Nothing is shown
/// before the server has answered, and steps that are done stay done when a later one fails.
extension ProjectModel {
    /// The answer to publishing. A number that is missing and one that is null say different things.
    private struct Published: Decodable {
        let draft: GameDraft
        /// The rooms could not be reached.
        let isUnheard: Bool

        private enum CodingKeys: String, CodingKey { case notified }

        init(from decoder: Decoder) throws {
            draft = try GameDraft(from: decoder)
            let c = try decoder.container(keyedBy: CodingKeys.self)
            isUnheard = try c.contains(.notified) && c.decodeNil(forKey: .notified)
        }
    }

    /// Runs one piece of work. Returns the reason when it failed, nil when it is done.
    private func run(_ first: Work, _ steps: () async throws -> Notice?) async -> ProjectFailure? {
        // Nil would tell the caller that its work is done.
        guard work == nil else { return .busy }
        work = first
        var failure: ProjectFailure?
        var notice: Notice?
        do {
            notice = try await steps()
        } catch {
            // Also a request that was cut off did not succeed.
            failure = ProjectFailure(error) ?? .offline
        }
        work = nil
        if failure == .missing { await reload() }
        if let notice { onNotice(notice) }
        return failure
    }

    /// The answer is missing, or a gateway gave up waiting for it. The work may be done.
    private func isUnclear(_ error: any Error) -> Bool { [.offline, .server].contains(ProjectFailure(error)) }

    // MARK: Saving

    /// Saves the edits. A listing that changed elsewhere ends in `conflict` and `.conflict`.
    @discardableResult
    func save() async -> ProjectFailure? {
        await run(.saving) {
            try await saveSteps()
            return .saved
        }
    }

    private func saveSteps() async throws {
        guard let mine = edits, mine.hasChanges else { return }
        work = .saving
        await board.keep(mine)
        try await sendPictures()
        work = .saving
        try await update(canRetry: true)
    }

    /// Three at a time. Each one that arrived is remembered, so a retry goes on after it.
    private func sendPictures() async throws {
        guard let mine = edits else { return }
        let waiting = mine.artwork.compactMap { art -> (UUID, URL)? in
            guard art.fileID == nil, case .picked(let file) = art.source else { return nil }
            return (art.id, board.store.picture(file, of: mine.id))
        }
        guard !waiting.isEmpty else { return }
        work = .pictures(0)
        var shares = [Double](repeating: 0, count: waiting.count)
        let (steps, report) = AsyncStream<(Int, Double)>.makeStream(bufferingPolicy: .bufferingNewest(64))
        let progress = Task {
            for await (index, share) in steps {
                shares[index] = max(shares[index], share)
                if case .pictures = work { work = .pictures(shares.reduce(0, +) / Double(shares.count)) }
            }
        }
        defer {
            report.finish()
            progress.cancel()
        }
        try await withThrowingTaskGroup(of: (UUID, String).self) { [upload] group in
            var next = 0
            func start() {
                guard next < waiting.count else { return }
                let (index, id, url) = (next, waiting[next].0, waiting[next].1)
                next += 1
                group.addTask {
                    guard let data = try? Data(contentsOf: url) else { throw ProjectFailure.image }
                    return (id, try await upload(data) { report.yield((index, $0)) })
                }
            }
            for _ in 0..<3 { start() }
            while let (id, file) = try await group.next() {
                if let index = edits?.artwork.firstIndex(where: { $0.id == id }) { edits?.artwork[index].fileID = file }
                if let edits { await board.keep(edits) }
                start()
            }
        }
    }

    private func update(canRetry: Bool) async throws {
        guard let mine = edits, let project else { return }
        let untitled = untitled(mine.form.mainLanguage)
        let body = ListingBody(mine, untitled: untitled)
        if mine.isArtworkChanged, mine.artwork.gallery(in: mine.savedImages) == nil { throw ProjectFailure.image }
        do {
            if !body.isEmpty {
                let answer: GameDraft = try await api.client.request(.patch("games/\(project.id)", body: body))
                self.project = project.taking(answer)
            }
            await finishSaving()
        } catch {
            guard let failure = ProjectFailure(error) else { throw error }
            // An upload is only good for a while. The next attempt sends the pictures again.
            if failure == .image {
                edits?.forgetUploads()
                await keep()
            }
            guard [.conflict, .imageGone, .offline, .server].contains(failure) else { throw error }
            guard let fresh: GameDraft = try? await api.client.request(draftRequest(cache: false)) else { throw error }
            let theirs = Project(fresh)
            self.project = theirs
            if theirs.updatedAt != mine.savedAt, mine.isSaved(in: theirs, untitled: untitled) {
                await finishSaving()
            } else if mine.conflicts(with: theirs) {
                conflict = theirs
                throw ProjectFailure.conflict
            } else if theirs.updatedAt != mine.savedAt, canRetry {
                // Only a version was added, which also counts as a change of the project.
                edits?.move(to: theirs)
                try await update(canRetry: false)
            } else {
                throw error
            }
        }
    }

    private func finishSaving() async {
        guard let project else { return }
        edits = ProjectEdits(project)
        conflict = nil
        board.apply(project)
        await board.drop(project.id)
        _ = try? await read(cache: false)
    }

    // MARK: Versions

    /// The newest version with the saved listing in it. Makes one from the same files when the
    /// listing moved on, because a version never changes.
    private func currentVersion() async throws -> GameBuild {
        guard let project, project.latest > 0 else { throw ProjectFailure.missing }
        let newest: GameBuild = try await version(project.latest)
        if newest.manifest == project.listing { return newest }
        work = .version
        let made = try await reuseSteps(newest.version)
        guard let listing = self.project?.listing, made.manifest == listing else { throw ProjectFailure.draftMoved }
        return made
    }

    private func version(_ number: Int) async throws -> GameBuild {
        if let known = builds.items.first(where: { $0.version == number }) { return known }
        await builds.refresh()
        guard let found = builds.items.first(where: { $0.version == number }) else { throw builds.refreshError ?? ProjectFailure.missing }
        return found
    }

    private func reuseSteps(_ number: Int) async throws -> GameBuild {
        let before = project?.latest ?? 0
        let made: GameBuild
        do {
            made = try await api.build.reuse(number, game: id)
        } catch {
            // Asking twice would make two versions. Look first whether the first one is there.
            guard isUnclear(error), let fresh = try? await read(cache: false), fresh.latest > before else { throw error }
            await builds.refresh()
            guard let found = builds.items.first(where: { $0.version == fresh.latest && $0.manifest == fresh.listing }) else { throw error }
            return found
        }
        _ = try? await read(cache: false)
        await builds.refresh()
        return made
    }

    /// A new private version from the files of an older one and the saved listing.
    func reuse(_ number: Int) async -> ProjectFailure? {
        await run(.version) { .versionMade(try await reuseSteps(number).version) }
    }

    // MARK: Play link

    /// Saves, makes a version when it has to, and puts it on the link.
    /// - Parameter isQuiet: whoever asked goes on with the link and says so.
    func goLive(isQuiet: Bool = false) async -> ProjectFailure? {
        await run(.saving) {
            try await saveSteps()
            work = .version
            let notice = try await link(try await currentVersion().version)
            return isQuiet ? nil : notice
        }
    }

    /// Puts one version on the link, as it is.
    func setLink(_ number: Int) async -> ProjectFailure? {
        await run(.link) { try await link(number) }
    }

    private func link(_ number: Int) async throws -> Notice {
        work = .link
        do {
            project?.link = try await api.build.setPlayLink(number, game: id)
        } catch {
            guard isUnclear(error), let fresh = try? await read(cache: false), fresh.link?.version == number else { throw error }
        }
        _ = try? await read(cache: false)
        return .linkLive(number)
    }

    func removeLink() async -> ProjectFailure? {
        await run(.unlinking) {
            do {
                try await api.build.removePlayLink(id)
                project?.link = nil
            } catch {
                guard isUnclear(error), let fresh = try? await read(cache: false), fresh.link == nil else { throw error }
            }
            _ = try? await read(cache: false)
            return .linkRemoved
        }
    }

    // MARK: Store

    /// Checks the newest version, or an older one as it is.
    /// - Parameter isQuiet: the check is one step of publishing, which says how it went.
    func review(_ number: Int? = nil, isQuiet: Bool = false) async -> ProjectFailure? {
        await run(.review) {
            if number == nil { try await saveSteps() }
            let version = if let number { number } else { try await currentVersion().version }
            work = .review
            let review = try await api.build.review(version, game: id)
            if project?.latest == version { project?.review = review }
            async let versions: Void = builds.refresh()
            _ = try? await read(cache: false)
            await versions
            guard !isQuiet else { return nil }
            switch review.decision {
            case .pending: return .inReview
            case .approved: return .approved
            case .changesRequested: return .changesRequested
            case nil: return nil
            }
        }
    }

    /// - Parameter live: the Store version the person saw while deciding.
    func publish(_ number: Int, replacing live: Int?, restartsPlayers: Bool) async -> ProjectFailure? {
        await run(.publishing(number)) {
            let request = BuildAPI.publishing(number, game: id, expecting: live, notice: restartsPlayers ? .reload : .notify)
            do {
                let answer: Published = try await api.client.request(request)
                project = project?.taking(answer.draft)
                await afterRelease()
                return answer.isUnheard ? .publishedUnheard : .published(number)
            } catch {
                // The server puts the files on the edge first, which can take longer than the app
                // waits for an answer. The project says how it ended.
                if ProjectFailure(error) == .offline, live != number, await isPublished(number) {
                    await afterRelease()
                    return .published(number)
                }
                await afterRelease()
                if isUnclear(error), live != number, project?.live == number { return .published(number) }
                throw error
            }
        }
    }

    private func isPublished(_ number: Int) async -> Bool {
        for _ in 0..<18 {
            if let fresh = try? await read(cache: false), fresh.live == number { return true }
            guard (try? await sleep(.seconds(5))) != nil else { return false }
        }
        return false
    }

    private func afterRelease() async {
        async let versions: Void = builds.refresh()
        _ = try? await read(cache: false)
        await versions
    }

    func removeFromStore() async -> ProjectFailure? {
        await run(.removing) {
            do {
                project = project?.taking(try await api.build.unpublish(id))
            } catch {
                guard isUnclear(error), let fresh = try? await read(cache: false), fresh.live == nil else { throw error }
            }
            await afterRelease()
            return .removed
        }
    }
}
