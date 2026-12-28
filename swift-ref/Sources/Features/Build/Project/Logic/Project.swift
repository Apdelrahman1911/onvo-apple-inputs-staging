import Foundation

/// A creator's own game: the editable listing, and where versions of it can be played.
@dynamicMemberLookup
struct Project: Sendable, Hashable, Identifiable {
    let id: String
    /// As it came, for screens that take the draft itself.
    let draft: GameDraft
    var listing: GameManifest
    /// The number of the newest version, 0 before the first one.
    var latest: Int
    /// The version in the Store.
    var live: Int?
    /// Goes back to the server with an edit, exactly as it came.
    var updatedAt: String
    /// The check of the newest version.
    var review: GameReview?
    /// The public version can be in review while work continues on a later version.
    var liveReview: GameReview?
    var link: GamePlayLink?
    /// The listing differs from the one of the newest version. Nil while unknown.
    var isListingChanged: Bool?
    var galleryLimit: Int

    init(_ draft: GameDraft) {
        id = draft.id
        self.draft = draft
        listing = draft.manifest
        latest = draft.latest
        live = draft.live
        updatedAt = draft.updatedAt
        review = draft.latestReview
        liveReview = draft.liveReview
        link = draft.playLink
        isListingChanged = draft.draftChanged
        galleryLimit = draft.galleryLimit ?? GameLimits.images
    }

    subscript<Value>(dynamicMember path: KeyPath<GameManifest, Value>) -> Value { listing[keyPath: path] }

    var updated: Date? { RelativeTime.date(from: updatedAt) }

    /// Takes over the answer of a write. It says nothing about the link and the check, and
    /// that does not mean that they are gone.
    func taking(_ answer: GameDraft) -> Project {
        var next = Project(answer)
        next.link = answer.playLink ?? link
        next.galleryLimit = answer.galleryLimit ?? galleryLimit
        next.review = answer.latestReview ?? (answer.latest == latest ? review : nil)
        next.liveReview = answer.liveReview ?? (answer.live == live ? liveReview : nil)
        return next
    }
}

extension Project {
    enum Status: Hashable, Sendable {
        /// `behind`: the listing or a newer version is ahead of what players get.
        case store(version: Int, behind: Bool)
        case link(version: Int, behind: Bool)
        case inReview, approved, changesRequested, draft
    }

    var liveInReview: Bool {
        guard let live else { return false }
        let current = liveReview?.version == live ? liveReview : review
        return current?.version == live && current?.decision == .pending
    }

    var status: Status {
        let isEdited = isListingChanged ?? false
        let decision = review?.version == latest ? review?.decision : nil
        if liveInReview || (!isEdited && decision == .pending) { return .inReview }
        if let live { return .store(version: live, behind: isEdited || live != latest) }
        if let link { return .link(version: link.version, behind: isEdited || link.version != latest) }
        if !isEdited, decision == .approved { return .approved }
        if !isEdited, decision == .changesRequested { return .changesRequested }
        return .draft
    }

    /// A game in the Store counts only there, even when it has a link too.
    var place: AppLink.ProjectFilter { live != nil ? .published : link != nil ? .live : .drafts }

    /// Only a live destination for this exact version can open it with other players.
    func playID(for version: Int) -> String? {
        if live == version { return id }
        return link?.version == version ? link?.id : nil
    }

    /// Prefer the newest shared version, keeping the Store address for a tie.
    var sharedID: String? {
        if let live, live >= (link?.version ?? 0) { return id }
        return link?.id
    }

    /// Store feedback and repairs stay in the Store section.
    enum NextStep: Hashable, Sendable { case addBuild, createLink, updateStore, updateLink, share }

    /// - Parameter isCurrent: the newest version has exactly the listing on screen.
    func nextStep(isCurrent: Bool) -> NextStep {
        if latest == 0 { return .addBuild }
        if isCurrent, playID(for: latest) != nil { return .share }
        let decision = review?.version == latest ? review?.decision : nil
        if live != nil, !isCurrent || decision == nil || decision == .approved { return .updateStore }
        return link == nil ? .createLink : .updateLink
    }

    /// Where the way into the Store stands.
    enum StoreStage: Hashable, Sendable { case needsBuild, published, inReview, approved, changesRequested, needsUpdate, needsReview }

    func storeStage(isCurrent: Bool) -> StoreStage {
        if latest == 0 { return .needsBuild }
        if isCurrent, live == latest { return liveInReview ? .inReview : .published }
        if isCurrent, let review, review.version == latest {
            if review.decision == .pending { return .inReview }
            if review.decision == .approved { return .approved }
            if review.decision == .changesRequested { return .changesRequested }
        }
        return live != nil ? .needsUpdate : .needsReview
    }

    /// What one version of the game is right now.
    enum VersionState: Hashable, Sendable { case storeAndLink, store, link, inReview, approved, changesRequested, isPrivate }

    func state(of build: GameBuild) -> VersionState {
        let isLive = live == build.version
        let isLinked = link?.version == build.version
        switch build.review?.decision {
        case .pending: return .inReview
        case _ where isLive && liveInReview: return .inReview
        case _ where isLive: return isLinked ? .storeAndLink : .store
        case _ where isLinked: return .link
        case .approved: return .approved
        case .changesRequested: return .changesRequested
        case nil: return .isPrivate
        }
    }

    /// In the title, the permanent name or a translated title. Ignores case, accents and the
    /// short vowels of Arabic.
    func matches(_ search: String) -> Bool {
        let wanted = Self.plain(search)
        guard !wanted.isEmpty else { return true }
        return ([listing.title, id] + listing.translations.values.map(\.title)).contains { Self.plain($0).contains(wanted) }
    }

    private static func plain(_ text: String) -> String {
        let marks: Set<Unicode.GeneralCategory> = [.nonspacingMark, .enclosingMark]
        var plain = String.UnicodeScalarView()
        plain.append(contentsOf: text.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars
            .filter { !marks.contains($0.properties.generalCategory) && $0 != "\u{0640}" })
        return String(plain).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Project.StoreStage {
    var action: String {
        switch self {
        case .inReview: "ui.status.inReview"
        case .approved, .published: "studio.store.publishTitle"
        case .changesRequested: "studio.next.fixReview"
        case .needsReview, .needsUpdate, .needsBuild: "studio.store.submit"
        }
    }

    func note(hasLive: Bool) -> String {
        switch self {
        case .approved: "studio.store.note.approved"
        case .published: "studio.store.note.published"
        case .inReview: hasLive ? "studio.store.note.update" : "studio.store.note.pending"
        case .changesRequested: "studio.store.details.new"
        case .needsBuild, .needsReview, .needsUpdate:
            hasLive ? "studio.store.note.update" : "studio.store.note.first"
        }
    }
}
