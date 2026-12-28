import Foundation

/// Sheets that can open from anywhere. A sheet that belongs to one screen stays in that screen.
enum AppSheet: Identifiable {
    case signIn(SignInReason)
    case compose(ComposeDraft)
    case composeStory(StoryDraft)
    /// A post, a person or another piece with an address: people here, other apps, and a picture for stories.
    case share(ShareItem)
    /// People, groups, a post, a story or a link. With a room it is an invitation to it.
    case shareGame(Game, room: GameShareRoom?)
    /// Without a game the sheet starts with choosing one.
    case createRoom(GameTarget?)
    /// A build chat that starts from the idea of a game.
    case remix(GameTarget)
    case roomPreview(RoomTarget)
    /// Somebody one only wants a look at, such as the maker of a game. The page below stays where it is.
    case profile(ProfileTarget)
    case report(ReportTarget)
    case membership(MembershipFocus?)
    /// ONVO Plus for somebody else.
    case gift(Author)
    /// A gift that came for this member, by its order.
    case giftArrival(String)
    /// An own game for the own profile, with a few words.
    case pinGame(Game)
    case myLink
    case resetPassword(token: String)
    case verifyEmail(token: String)
    case agentRequest(String)
    case authorize(URL)
    case page(URL)

    var id: String {
        switch self {
        case .signIn: "sign-in"
        case .compose(let draft): "compose/\(draft.id)"
        case .composeStory(let draft): "story/\(draft.id)"
        case .share(let item): "share/\(item.id)"
        case .shareGame(let game, let room): "share/\(game.id)/\(room?.id ?? "")"
        case .createRoom(let game): "create-room/\(game?.id ?? "")"
        case .remix(let game): "remix/\(game.id)"
        case .roomPreview(let room): "room/\(room.id)"
        case .profile(let target): "profile/\(target.handle)"
        case .report(let target): "report/\(target.kind.rawValue)/\(target.id)"
        case .membership: "membership"
        case .gift(let person): "gift/\(person.id)"
        case .giftArrival(let order): "gift-arrival/\(order)"
        case .pinGame(let game): "pin/\(game.id)"
        case .myLink: "my-link"
        case .resetPassword: "reset-password"
        case .verifyEmail: "verify-email"
        case .agentRequest(let id): "agent/\(id)"
        case .authorize(let url), .page(let url): url.absoluteString
        }
    }
}

extension AppSheet {
    /// A story is made as large as it will be seen.
    var fillsScreen: Bool { if case .composeStory = self { true } else { false } }
}

/// What a guest wanted to do. The sign-in sheet says why an account helps with exactly that.
enum SignInReason: String, CaseIterable, Hashable {
    case general, post, react, follow, save, rate, bookmarks, notifications, messages, profile
    case build, host, join, library, settings, approve, plans
}

/// What led to the plans, so that they open with the right plan and benefit.
struct MembershipFocus: Hashable {
    enum Topic: String, CaseIterable, Hashable { case rooms, voice, messages, builder, remix, badge, profile, links, themes, crew }

    var plan: AppLink.Plan?
    var topic: Topic?
}

/// What the composer starts with.
struct ComposeDraft: Identifiable {
    let id = UUID()
    var text = ""
    var game: Game?
    var room: GameShareRoom?
    /// How the game is attached: as a recommendation, a call for players or an open room.
    var kind: GameShareKind = .game
    /// Opens the photo picker at once.
    var startsWithPhotos = false
}

/// What a new story starts with. Without anything it begins with the choice.
struct StoryDraft: Identifiable {
    let id = UUID()
    var game: Game?
    var room: GameShareRoom?
    var kind: GameShareKind = .game
    /// Photos that are chosen already. They make a story of their own and leave a kept draft alone.
    var photos: [StoryComposerModel.PhotoSource] = []
    /// What lies on it from the beginning.
    var art = StoryArt()
}
