import Foundation
import Observation

/// Where the app is, and the only way to go somewhere else.
///
/// Screens push with `NavigationLink(value: Route…)` or `open(_:)`. Links, pushes and
/// other tabs go through the router too, so there is one rule for each kind of address.
@MainActor @Observable
final class AppRouter {
    /// One tab: its stack, and a signal for its root to scroll up or refresh.
    @MainActor @Observable
    final class Stack {
        var path: [Route] = []
        /// Counts taps on the tab that is already open at its root.
        fileprivate(set) var retaps = 0
    }

    /// There is room for a list and what was chosen from it. Only the shell of an iPad sets this.
    var isWide = false
    /// Whether the list of a tab is known to be empty. Set by the shell.
    var hasNothing: (AppTab) -> Bool = { _ in false }

    private(set) var tab: AppTab = .home
    /// The stack of a page that lies in a sheet, over the app or over a running game. What is opened
    /// from there stays there, and closing the sheet leads back to where everything was.
    private(set) var inner: Stack?
    let stacks: [AppTab: Stack] = Dictionary(uniqueKeysWithValues: AppTab.allCases.map { ($0, Stack()) })

    var sheet: AppSheet?
    /// The story viewer covers everything, so it is not a sheet.
    var story: StoryTarget?

    // Choices inside a tab that a link can make too.
    var homeFeed: AppLink.HomeFeed = .forYou
    var projectFilter: AppLink.ProjectFilter = .all
    /// A link asked for the rooms of several games. The directory takes them and clears this.
    var roomGames: [String] = []

    /// False for a guest who looks around without an account.
    @ObservationIgnored var isMember: () -> Bool = { true }
    /// The running game makes room for what opens next. Set by the shell.
    @ObservationIgnored var makeRoom: () -> Void = {}
    /// Closes sheets that single screens have open. They would swallow whatever a link opens.
    @ObservationIgnored var closeLocalSheets: () -> Void = {}
    /// A link that arrived before there was a screen to show it on.
    @ObservationIgnored private var waiting: AppLink?
    /// A change of the language replaces the shell, and the new one appears before the old one
    /// is gone. Both count.
    @ObservationIgnored private var shells = 0
    @ObservationIgnored private var afterSignIn: (() -> Void)?

    var stack: Stack { stacks[tab]! }

    // MARK: Moving

    /// A tap in the tab bar. On the open tab it goes back to the root, then to the top.
    func select(_ next: AppTab) {
        guard next == tab else {
            tab = next
            return
        }
        if splits(tab) {
            backToList()
        } else if stack.path.isEmpty {
            stack.retaps += 1
        } else {
            stack.path.removeAll()
        }
    }

    /// Pushes on the current tab, so the way back leads where the person came from.
    func open(_ route: Route) {
        if let inner {
            if inner.path.last != route { inner.path.append(route) }
            return
        }
        leaveCovers()
        if route.isList, splits(tab) { return stack.openList(route) }
        // A second tap while the first push is still on its way.
        guard stack.path.last != route else { return }
        stack.path.append(route)
    }

    /// Switches to a tab and shows exactly this there.
    func open(_ route: Route?, in next: AppTab) {
        leaveCovers()
        tab = next
        stack.path = route.map { [$0] } ?? []
    }

    func present(_ next: AppSheet) {
        makeRoom()
        story = nil
        guard inner != nil, sheet == nil else { return sheet = next }
        // That page belongs to a screen or to the player, and two sheets can not be up at once.
        closeLocalSheets()
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            sheet = next
        }
    }

    /// A page in a sheet came up, or went away.
    func enter(_ stack: Stack) { inner = stack }
    func leave(_ stack: Stack) { if inner === stack { inner = nil } }

    func show(story target: StoryTarget) {
        makeRoom()
        sheet = nil
        story = target
    }

    private func leaveCovers() {
        makeRoom()
        sheet = nil
        story = nil
    }

    // MARK: Members and guests

    /// Runs an action that needs an account. A guest signs in first and then stays
    /// where they were, with the action done.
    func asMember(_ reason: SignInReason, _ action: @escaping () -> Void) {
        guard !isMember() else { return action() }
        afterSignIn = action
        // The sheet of a single screen would lie over the sign-in.
        if sheet == nil, story == nil { closeLocalSheets() }
        // A sheet can not open below the story that asked for it.
        story = nil
        sheet = .signIn(reason)
    }

    /// Called once the new account is loaded.
    func signedIn() {
        let action = afterSignIn
        afterSignIn = nil
        if case .signIn = sheet { sheet = nil }
        // The sheet has to be gone first, because the action may open another one.
        guard let action else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            action()
        }
    }

    /// The sheet was swiped away. A guest who changed their mind signs in later without surprises.
    /// It also runs for a sheet that made room for the sign-in, whose action still waits.
    func sheetClosed() {
        if sheet == nil, !isMember() { afterSignIn = nil }
    }

    /// Another account, or none: nothing of the last one may stay on screen.
    func reset() {
        for stack in stacks.values { stack.path.removeAll() }
        sheet = nil
        story = nil
        afterSignIn = nil
        waiting = nil
        importFile = nil
        tab = .home
        homeFeed = .forYou
        projectFilter = .all
        roomGames = []
    }

    // MARK: A list and its page side by side

    /// Whether a tab shows its list and the chosen page next to each other. The path stays the
    /// same either way, so a window can change its size at any time.
    func splits(_ tab: AppTab) -> Bool {
        guard isWide, isMember() else { return false }
        switch tab {
        case .inbox: break
        case .build:
            // Its first page is no list and needs the whole window.
            guard let first = stacks[.build]!.path.first, first.isList else { return false }
            return !(first == .projects && stacks[.build]!.detail.isEmpty && hasNothing(.build))
        case .home, .games, .you: return false
        }
        // An empty list explains itself better with the whole page.
        return !(stacks[tab]!.path.isEmpty && hasNothing(tab))
    }

    /// Opens what was chosen from the list of this tab: beside the list, in place of what was
    /// there, or on top of the list where there is only room for one.
    func show(_ route: Route) {
        guard inner == nil, splits(tab) else { return open(route) }
        leaveCovers()
        stack.show(route)
    }

    /// The page beside a list lies on nothing, so dismissing it does nothing. This takes it away.
    /// - Returns: false when the page is not there and has to be dismissed.
    func clear(_ route: Route) -> Bool {
        guard inner == nil, splits(tab), stack.detail == [route] else { return false }
        stack.path = stack.list
        return true
    }

    /// First back to the page that was chosen, then to the main list, then to its top. What is
    /// open stays, because it does not hide the list.
    private func backToList() {
        if stack.detail.count > 1 {
            stack.path = stack.list + stack.detail.prefix(1)
        } else if !stack.list.isEmpty {
            stack.path = stack.list.contains(where: \.isOverPage) ? [] : stack.detail
        } else {
            stack.retaps += 1
        }
    }

    // MARK: Links

    /// A link from outside the app. It waits until the account is loaded.
    func receive(_ link: AppLink) {
        guard shells > 0 else { return waiting = link }
        closeLocalSheets()
        open(link)
    }

    /// The shell is on screen, for a member or a guest.
    func ready() {
        shells += 1
        guard let link = waiting else { return }
        waiting = nil
        open(link)
    }

    func notReady() { shells = max(0, shells - 1) }

    var hasWaitingLink: Bool { waiting != nil }
    /// There is a shell that can show sheets and pages.
    var isReady: Bool { shells > 0 }

    /// A link that was tapped inside the app. Its page opens on top of this one, so the way back
    /// leads to where it was read. What is no single page goes to its place as always.
    func follow(_ link: AppLink) {
        switch link {
        case .thread(let post, let message): open(.thread(postId: post, messageId: message))
        case .profile(let handle, let section): open(.profile(ProfileTarget(handle: handle, section: section)))
        case .ask(let handle): open(.profile(ProfileTarget(handle: handle, asks: true)))
        case .feedCategory(let slug): open(.category(slug: slug))
        case .game(let id): open(.game(GameTarget(id: id)))
        case .gameReplies(let id, let comment): open(.game(GameTarget(id: id, focus: .replies(comment: comment))))
        case .play(let id): open(.game(GameTarget(id: id, focus: .play)))
        case .rooms(let games) where games.count == 1: open(.rooms(GameTarget(id: games[0])))
        default: open(link)
        }
    }

    /// Opens what an address stands for: a web link, a push, a QR code.
    func open(_ link: AppLink) {
        switch link {
        case .home(let feed):
            homeFeed = feed
            open(nil, in: .home)
        case .thread(let post, let message): open(.thread(postId: post, messageId: message), in: .home)
        case .story(let id, let owner, let panel): show(story: StoryTarget(id: id, owner: owner, panel: panel))
        case .profile(let handle, let section): open(.profile(ProfileTarget(handle: handle, section: section)), in: .home)
        case .ask(let handle): open(.profile(ProfileTarget(handle: handle, asks: true)), in: .home)
        case .feedCategory(let slug): open(.category(slug: slug), in: .home)
        case .bookmarks: member(.bookmarks) { $0.open(.bookmarks, in: .you) }
        case .notifications: member(.notifications) { $0.open(.notifications, in: .home) }

        case .store(let category):
            open(category.flatMap(GameCategory.init(rawValue:)).map { .genre($0) }, in: .games)
        case .game(let id): open(.game(GameTarget(id: id)), in: .games)
        case .gameReplies(let id, let comment):
            open(.game(GameTarget(id: id, focus: .replies(comment: comment))), in: .games)
        case .play(let id): open(.game(GameTarget(id: id, focus: .play)), in: .games)
        case .preview(let game, let version): open(ProjectTarget(id: game, version: version))
        case .room(let game, let id):
            // Behind the sheet stays whatever the person was doing.
            present(.roomPreview(RoomTarget(id: id, game: GameTarget(id: game))))
        case .rooms(let games):
            roomGames = games.count > 1 ? games : []
            open(.rooms(games.count == 1 ? GameTarget(id: games[0]) : nil), in: .games)
        case .createRoom(let game): member(.host) { $0.present(.createRoom(GameTarget(id: game))) }
        case .library(let shelf):
            member(.library) { $0.open(.library(shelf), in: .games) }

        case .build: open(nil, in: .build)
        case .remix(let game): member(.build) { $0.present(.remix(GameTarget(id: game))) }
        case .projects(let filter):
            member(.build) {
                $0.projectFilter = filter
                $0.open(.projects, in: .build)
            }

        case .project(let game, let section): open(ProjectTarget(id: game, section: section))

        case .inbox: member(.messages) { $0.open(nil, in: .inbox) }
        case .inboxShelf(let shelf): member(.messages) { $0.open(.inboxShelf(shelf), in: .inbox) }
        case .direct(let handle): member(.messages) { $0.open(.direct(ChatPeer(handle: handle)), in: .inbox) }
        case .group(let id): member(.messages) { $0.open(.group(id: id), in: .inbox) }
        case .question(let id): member(.messages) { $0.open(.question(messageId: id), in: .inbox) }

        case .myLink: member(.profile) { $0.present(.myLink) }
        case .settings(let section): member(.settings) { $0.open(.settings(section), in: .you) }
        case .membership(let plan): member(.plans) { $0.present(.membership(MembershipFocus(plan: plan))) }
        case .signIn: asMember(.general) {}
        case .resetPassword(let token): present(.resetPassword(token: token))
        case .verifyEmail(let token): present(.verifyEmail(token: token))
        case .agentRequest(let id): member(.approve) { $0.present(.agentRequest(id)) }
        case .authorize(let url): member(.approve) { $0.present(.authorize(url)) }
        case .page(let url): present(.page(url))
        }
    }

    /// A game file that another app handed over. Build takes it and clears it.
    var importFile: URL?

    /// An own game, with the list of all of them behind it.
    func open(_ project: ProjectTarget) {
        member(.build) {
            $0.open(.projects, in: .build)
            $0.stack.path.append(.project(project))
        }
    }

    private func member(_ reason: SignInReason, _ action: @escaping (AppRouter) -> Void) {
        asMember(reason) { [weak self] in self.map(action) }
    }
}
