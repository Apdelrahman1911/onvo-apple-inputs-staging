import Foundation

/// Words that several screens of Build share.
@MainActor
enum StudioText {
    static var language: String { L.shared.locale.rawValue }

    static func title(_ project: Project) -> String { project.listing.text(in: language).title }
    static func title(_ build: GameBuild) -> String { build.manifest.text(in: language).title }

    /// The name while it is edited, in the language of the app if there is one.
    static func title(_ form: ListingForm) -> String {
        let own = ListingLanguage(rawValue: language).map { form[$0].title } ?? ""
        let main = form[form.mainLanguage].title
        return [own, main].first { !$0.allSatisfy(\.isWhitespace) } ?? tr("studio.new.untitled")
    }

    static func capacity(_ listing: GameManifest) -> String {
        listing.isMultiplayer ? tr("studio.players.max", count: listing.capacity) : tr("games.card.solo")
    }

    /// "Multiplayer · 1–8 players"
    static func players(_ listing: GameManifest) -> String {
        guard listing.isMultiplayer else { return tr("studio.project.solo") }
        let range = GameFormat.players(listing)
        let players = listing.minPlayers == listing.capacity
            ? tr("games.card.players", count: listing.capacity, ["range": range]) : tr("games.card.players.other", ["range": range])
        return tr("studio.project.multiplayer") + " · " + players
    }

    static func version(_ number: Int) -> String { OnvoFormat.leftToRight("v\(number)") }
    static func date(_ date: Date?) -> String? { date.map { OnvoFormat.date($0) } }
    static func time(_ date: Date?) -> String? { date.map { OnvoFormat.dateTime($0) } }

    static func access(guests: Bool) -> String { tr(guests ? "studio.build.guests" : "studio.build.account") }

    static func languages(_ codes: some Collection<String>) -> String {
        let names = ListingLanguage.allCases.filter { codes.contains($0.rawValue) }.map { tr("games.language.\($0.rawValue)") }
        return names.isEmpty ? tr("studio.listing.languages.none") : OnvoFormat.list(names)
    }

    // MARK: States

    static func status(_ status: Project.Status) -> String {
        switch status {
        case .store(let version, let behind): tr(behind ? "studio.status.publishedUpdate" : "studio.status.published", ["version": version])
        case .link(let version, let behind): tr(behind ? "studio.status.linkUpdate" : "studio.status.link", ["version": version])
        case .inReview: tr("ui.status.inReview")
        case .approved: tr("studio.status.approved")
        case .changesRequested: tr("studio.status.changes")
        case .draft: tr("studio.status.draft")
        }
    }

    static func state(_ state: Project.VersionState) -> String {
        switch state {
        case .storeAndLink: tr("studio.build.state.both")
        case .store: tr("studio.build.state.store")
        case .link: tr("studio.build.state.link")
        case .inReview: tr("ui.status.inReview")
        case .approved: tr("studio.build.state.approved")
        case .changesRequested: tr("studio.build.state.changes")
        case .isPrivate: tr("studio.build.state.private")
        }
    }

    static func issue(_ issue: GameReview.Issue) -> String {
        let key = switch issue.field {
        case "title", "description", "cover": "studio.issue.\(issue.field)"
        // The server renamed it together with the format of a build.
        case "bundle", "archive": "studio.issue.bundle"
        default: "studio.issue.unknown"
        }
        return switch issue.language {
        case "ar": tr("studio.issue.inArabic", ["issue": tr(key)])
        case "en": tr("studio.issue.inEnglish", ["issue": tr(key)])
        default: tr(key)
        }
    }

    static func work(_ work: ProjectModel.Work) -> String {
        switch work {
        case .saving: tr("studio.edit.saving")
        case .pictures(let share): tr("studio.edit.images", ["percent": "\(Int((share * 100).rounded()))%"])
        case .version: tr("studio.upload.deploying")
        case .review: tr("studio.store.reviewing")
        case .publishing(let version): tr("studio.store.publishing", ["version": version])
        case .link, .unlinking, .removing: tr("studio.project.working")
        }
    }

    // MARK: A game without a name

    private static let table = StringTable(
        directory: Bundle.main.url(forResource: "Localization", withExtension: nil), languages: Set(ListingLanguage.allCases.map(\.rawValue)))

    /// In the main language of the game, which may be another one than that of the app.
    static func untitled(_ language: ListingLanguage) -> String {
        language.rawValue == Self.language ? tr("studio.new.untitled") : table.text("studio.new.untitled", language: language.rawValue)
    }
}
