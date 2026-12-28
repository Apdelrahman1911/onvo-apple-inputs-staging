import Foundation

/// Something that belongs to one login. Every part of a `MemberSession` is one, so nobody can add
/// a part without saying what happens to it when the login ends.
@MainActor
protocol LoginState: AnyObject {
    /// Stops what runs and forgets what is known. It also runs for the empty session of a guest,
    /// and never deletes what the person wrote: that is up to `UnsentWork`.
    func endLogin()
}

/// Everything that belongs to one login and is shared by several screens. The app makes a new one
/// for each account, so nothing of the last person can be left over. Guests have one too.
@MainActor
final class MemberSession: Identifiable {
    let live: LiveUpdates
    let games: GameChoices
    let rooms: RoomBoard
    let invites: InviteBoard
    let engagement: EngagementStore
    let posts = PostChanges()
    let stories: StoryTray
    let outbox: ChatOutbox
    let people: Relationships
    let settings: SettingsStore
    let membership: MembershipStore
    let gifts: GiftStore

    /// All of them. A test compares this list with the properties above.
    var parts: [any LoginState] {
        [live, games, rooms, invites, engagement, posts, stories, outbox, people, settings, membership, gifts]
    }

    /// - Parameter unsent: replies from before this login that its owner may finish.
    init(api: OnvoAPI, account: String?, unsent: UnsentReplies = UnsentReplies()) {
        live = LiveUpdates(client: api.client)
        games = GameChoices(api: api, unsent: unsent)
        rooms = RoomBoard(api: api)
        invites = InviteBoard(api: api)
        engagement = EngagementStore(api: api, unsent: unsent)
        stories = StoryTray(api: api)
        outbox = ChatOutbox(api: api, account: account)
        people = Relationships(api: api)
        settings = SettingsStore(api: api)
        membership = MembershipStore(api: api)
        gifts = GiftStore(api: api, shop: PlanShops.gifts())
    }

    func end() { parts.forEach { $0.endLogin() } }
}

extension LiveUpdates: LoginState { func endLogin() { reset() } }
extension RoomBoard: LoginState { func endLogin() { signedOut() } }
extension InviteBoard: LoginState { func endLogin() { signedOut() } }
extension EngagementStore: LoginState { func endLogin() { end() } }
extension StoryTray: LoginState { func endLogin() { end() } }
extension ChatOutbox: LoginState { func endLogin() { signedOut() } }
extension SettingsStore: LoginState { func endLogin() { end() } }
extension MembershipStore: LoginState { func endLogin() { signedOut() } }
extension GiftStore: LoginState { func endLogin() { signedOut() } }

// These only remember and answer. Their memory goes with the session, and a request that still
// runs ends with the visit, see `VisitTokens`.
extension GameChoices: LoginState { func endLogin() {} }
extension PostChanges: LoginState { func endLogin() {} }
extension Relationships: LoginState { func endLogin() {} }
