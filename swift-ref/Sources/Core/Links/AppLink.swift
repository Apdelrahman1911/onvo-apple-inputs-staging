import Foundation

/// What a web address, a push notification or a QR code points at.
///
/// Reading a link never loads anything and never acts. The router decides what opening
/// it means, so a tapped invitation can show a room but cannot join it.
enum AppLink: Hashable, Sendable {
    enum HomeFeed: String, CaseIterable, Hashable, Sendable { case forYou, games, following }
    enum LibraryShelf: String, Hashable, Sendable, CaseIterable { case saved, played }
    enum ProjectFilter: String, Hashable, Sendable, CaseIterable { case all, published, drafts, live }
    enum ProfileSection: String, Hashable, Sendable, CaseIterable { case posts, games, replies, saved }
    /// The sheet a story opens with, for a push about it.
    enum StoryPanel: String, Hashable, Sendable { case comments, viewers, likes }
    /// Part of a project page in Build.
    enum ProjectSection: String, Hashable, Sendable, CaseIterable { case link, artwork, settings, builds, review }
    enum Plan: String, Hashable, Sendable { case plus, creator }
    /// The places for questions beside the inbox.
    enum InboxShelf: String, Hashable, Sendable, CaseIterable { case archive, sent }
    enum SettingsSection: String, Hashable, Sendable, CaseIterable {
        case account, appearance, crew, inbox, notifications, profile, safety, sessions
        case agents = "mcp"
        case membership = "premium"
    }

    case home(HomeFeed)
    case thread(post: String, message: String?)
    /// With the member it belongs to when the address says so, for the way on after it ended.
    case story(String, owner: String? = nil, panel: StoryPanel? = nil)
    /// A handle without the @, or an account ID from a push.
    case profile(String, ProfileSection?)
    /// A member's message link: their profile with the anonymous question box open.
    case ask(String)
    case feedCategory(String)
    case bookmarks
    case notifications

    case store(category: String?)
    case game(String)
    /// The replies of a game, at one of them.
    case gameReplies(String, comment: String?)
    /// A published game, or a private `link_…` build.
    case play(String)
    case preview(game: String, version: Int)
    case room(game: String, id: String)
    /// The directory, limited to these games when there are any.
    case rooms(games: [String])
    case createRoom(game: String)
    case library(LibraryShelf)

    case build
    case remix(String)
    case projects(ProjectFilter)
    case project(String, ProjectSection?)

    case inbox
    case inboxShelf(InboxShelf)
    case direct(String)
    case group(String)
    case question(String)

    case myLink
    case settings(SettingsSection?)
    /// The plans of the app. The price page of the website must not open inside the app.
    case membership(Plan?)
    case signIn
    /// From a mail. The token belongs to one account, whoever is signed in.
    case resetPassword(token: String)
    case verifyEmail(token: String)
    /// An AI agent that waits for permission.
    case agentRequest(String)
    /// Consent for another ONVO app that asks to use this account.
    case authorize(URL)
    /// One of our pages without a screen in the app, such as the terms.
    case page(URL)
}

extension AppLink {
    /// Nil when the address is not ours.
    init?(_ url: URL, site: URL) {
        guard let path = Self.path(of: url, site: site) else { return nil }
        let query = Self.query(of: url)
        let web = Self.webAddress(path, of: url, site: site)
        guard let first = path.first else {
            self = .home(.forYou)
            return
        }
        self = Self.known(first, Array(path.dropFirst()), query, fragment: url.fragment, web)
            ?? Self.member(first, Array(path.dropFirst()), query, fragment: url.fragment)
            ?? .page(web)
    }

    // MARK: Pages with a name of their own

    private static func known(_ first: String, _ rest: [String], _ query: [String: String], fragment: String?,
                              _ web: URL) -> AppLink? {
        let next = rest.first
        switch first.lowercased() {
        case "home", "timeline", "posts":
            if let next, isNumber(next) { return .thread(post: next, message: reply(fragment)) }
            guard let name = next ?? query["filter"] else { return .home(.forYou) }
            switch name {
            case "following": return .home(.following)
            case "games": return .home(.games)
            default: return next == nil ? .home(.forYou) : nil
            }
        case "thread":
            return next.flatMap { isNumber($0) ? .thread(post: $0, message: reply(fragment)) : nil }
        case "stories":
            return next.flatMap { isNumber($0) ? .story($0) : nil }
        case "discover":
            return next.flatMap { isSlug($0) ? .feedCategory($0) : nil } ?? .home(.forYou)
        case "bookmarks", "saved": return .bookmarks
        case "notifications": return .notifications
        case "id": return .myLink
        case "profile": return next.flatMap(handle).map { .profile($0, nil) }
        case "games": return games(rest, query)
        case "game": return next.flatMap { play($0, query) }
        case "rooms":
            guard next == "game", rest.count > 1 else { return .rooms(games: []) }
            return .rooms(games: rest[1].split(separator: ",").map(String.init).filter(isGame))
        case "library": return .library(next.flatMap(LibraryShelf.init) ?? .saved)
        case "studio":
            if let game = next == "remix" ? rest.dropFirst().first : query["remix"], isGame(game) { return .remix(game) }
            if let game = query["game"], isGame(game) { return .project(game, nil) }
            return .build
        case "my-games":
            if query["create"] == "1" { return .build }
            if let game = query["project"], isGame(game) { return .project(game, query["tab"].flatMap(ProjectSection.init)) }
            return .projects(next.flatMap(ProjectFilter.init) ?? .all)
        case "pricing": return .membership(query["upgrade"].flatMap(Plan.init))
        case "inbox": return inbox(rest)
        case "settings":
            if next == "mcp", let request = query["request"], isRequest(request) { return .agentRequest(request) }
            return .settings(next.flatMap(SettingsSection.init))
        case "login", "signup", "forgot-password": return .signIn
        case "reset-password": return query["token"].map { .resetPassword(token: $0) } ?? .signIn
        case "verify-email": return .verifyEmail(token: query["token"] ?? "")
        case "authorize": return .authorize(web)
        default: return nil
        }
    }

    private static func games(_ rest: [String], _ query: [String: String]) -> AppLink? {
        guard let first = rest.first else {
            switch query["view"] {
            case "rooms": return .rooms(games: [])
            case "library": return .library(query["shelf"].flatMap(LibraryShelf.init) ?? .saved)
            case "create": return .build
            case "studio": return .projects(.all)
            default: return .store(category: query["category"])
            }
        }
        if first == "category" { return .store(category: rest.count > 1 ? rest[1] : nil) }
        if first == "library" { return .library(rest.count > 1 && rest[1] == "played" ? .played : .saved) }
        if first == "mine" { return .projects(.all) }
        if first == "share" { return rest.count > 1 ? play(rest[1], query) : nil }
        guard isGame(first) else { return nil }
        guard rest.count > 1 else {
            return query["createRoom"] == "1" ? .createRoom(game: first) : .game(first)
        }
        switch rest[1] {
        case "play": return play(first, query)
        case "rooms": return rest.count > 2 && isRoom(rest[2]) ? .room(game: first, id: rest[2]) : .rooms(games: [first])
        case "preview": return rest.count > 2 ? Int(rest[2]).flatMap { $0 > 0 ? .preview(game: first, version: $0) : nil } : nil
        default: return .game(first)
        }
    }

    private static func play(_ game: String, _ query: [String: String]) -> AppLink? {
        guard isGame(game) else { return nil }
        if let room = query["join"], isRoom(room) { return .room(game: game, id: room) }
        return .play(game)
    }

    private static func inbox(_ rest: [String]) -> AppLink {
        if let shelf = rest.first.flatMap(InboxShelf.init) { return .inboxShelf(shelf) }
        guard rest.count > 1 else { return .inbox }
        switch rest[0] {
        case "direct": return handle(rest[1]).map { .direct($0) } ?? .inbox
        case "groups": return isNumber(rest[1]) ? .group(rest[1]) : .inbox
        case "anonymous": return isNumber(rest[1]) ? .question(rest[1]) : .inbox
        default: return .inbox
        }
    }

    // MARK: onvo.me/name

    /// Names that belong to the site. A member can not have them.
    private static let reserved: Set<String> = Set("""
        _next about api app ar art ask assets authorize blog bookmarks dashboard dashboard-preview design discover docs \
        docs-raw en events features film flags fonts forgot-password game games home icons id inbox join library licenses login \
        logout my-games notifications oauth oauth-callback people posts pricing privacy profile providers reset-password \
        rooms safety search settings share showcase signup snap-redirect social stills studio terms thread timeline ui v3 \
        verify-code verify-email
        """.split(separator: " ").map(String.init))

    private static func member(_ first: String, _ rest: [String], _ query: [String: String], fragment: String?) -> AppLink? {
        guard let name = handle(first) else { return nil }
        switch rest.first {
        case nil:
            if let story = query["story"], isNumber(story) { return .story(story, owner: name) }
            return fragment == "message" ? .ask(name) : .profile(name, nil)
        case "msg": return rest.count > 1 && isNumber(rest[1]) ? .thread(post: rest[1], message: reply(fragment)) : nil
        case let section?: return ProfileSection(rawValue: section).map { .profile(name, $0) }
        }
    }

    /// A member's name without its @, or nil when it can not be one.
    private static func handle(_ raw: String) -> String? {
        let explicit = raw.hasPrefix("@")
        let name = explicit ? String(raw.dropFirst()) : raw
        guard (1...60).contains(name.count), explicit || !reserved.contains(name.lowercased()),
              name.unicodeScalars.allSatisfy({ allowed.contains($0) }), name.contains(where: { $0 != "." }) else { return nil }
        // robots.txt, llms.txt and other files. Older names may contain a dot.
        return explicit || !fileEndings.contains(where: name.lowercased().hasSuffix) ? name : nil
    }

    private static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-")
    private static let fileEndings = [".txt", ".xml", ".json", ".ico", ".png", ".svg", ".js", ".md", ".html"]

    // MARK: Parts

    /// `#reply-42` names one reply in the thread.
    private static func reply(_ fragment: String?) -> String? {
        guard let fragment, fragment.hasPrefix("reply-") else { return nil }
        let id = String(fragment.dropFirst("reply-".count))
        return isNumber(id) ? id : nil
    }

    private static func isNumber(_ text: String) -> Bool {
        (1...19).contains(text.utf8.count) && text.utf8.allSatisfy { (48...57).contains($0) } && text.first != "0"
    }

    private static func isGame(_ text: String) -> Bool {
        guard (1...63).contains(text.utf8.count), let first = text.utf8.first, isLowerAlphanumeric(first) else { return false }
        return text.utf8.allSatisfy { isLowerAlphanumeric($0) || $0 == 45 || $0 == 95 }
    }

    /// What the server makes of 32 random bytes. It becomes a part of an address, so nothing else passes.
    private static func isRequest(_ text: String) -> Bool { (1...128).contains(text.utf8.count) && isSlug(text) }

    private static func isSlug(_ text: String) -> Bool {
        !text.isEmpty && text.utf8.allSatisfy { isLowerAlphanumeric($0) || (65...90).contains($0) || $0 == 45 || $0 == 95 }
    }

    private static func isRoom(_ text: String) -> Bool {
        text.utf8.count == 20 && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func isLowerAlphanumeric(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (97...122).contains(byte)
    }

    /// The parts of the path, for `https://onvo.me/games/x` and for `onvo://games/x`.
    private static func path(of url: URL, site: URL) -> [String]? {
        let parts = url.path.split(separator: "/").map(String.init)
        switch url.scheme?.lowercased() {
        case "onvo":
            guard let host = url.host, !host.isEmpty else { return parts }
            return [host] + parts
        case "https", "http":
            guard let host = url.host?.lowercased(), let own = site.host?.lowercased(),
                  host == own || host == "www." + own, url.port == site.port else { return nil }
            return parts
        default:
            return nil
        }
    }

    private static func query(of url: URL) -> [String: String] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.reduce(into: [:]) { result, item in
            if result[item.name] == nil { result[item.name] = item.value }
        }
    }

    /// The page on the site, also for an `onvo://` address.
    private static func webAddress(_ path: [String], of url: URL, site: URL) -> URL {
        guard url.scheme?.lowercased() == "onvo" else { return url }
        var parts = URLComponents(url: site, resolvingAgainstBaseURL: false)
        parts?.path = "/" + path.joined(separator: "/")
        parts?.percentEncodedQuery = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery
        return parts?.url ?? site
    }
}
