import Foundation

/// The client API catalog facade — mirrors the web `lib/api` `api` object.
/// Every domain namespace wraps the shared `APIClient`.
struct OnvoAPI: Sendable {
    let client: APIClient
    let auth: AuthAPI
    let posts: PostsAPI
    let users: UsersAPI
    let engage: EngageAPI
    let notifications: NotificationsAPI
    let stories: StoriesAPI
    let settings: SettingsAPI
    let reports: ReportsAPI
    let devices: DevicesAPI
    let subscriptions: SubscriptionsAPI
    let gifts: GiftsAPI
    let uploads: UploadsAPI
    let feed: FeedAPI
    let follows: FollowsAPI
    let questions: QuestionsAPI
    let direct: DirectAPI
    let groups: GroupsAPI
    let catalog: CatalogAPI
    let games: GamesAPI
    let ratings: RatingsAPI
    let comments: CommentsAPI
    let library: LibraryAPI
    let rooms: RoomsAPI
    let invites: InvitesAPI
    let build: BuildAPI
    let builder: BuilderAPI
    let agents: AgentsAPI
    let crew: CrewAPI

    init(client: APIClient) {
        self.client = client
        self.auth = AuthAPI(client: client)
        self.posts = PostsAPI(client: client)
        self.users = UsersAPI(client: client)
        self.engage = EngageAPI(client: client)
        self.notifications = NotificationsAPI(client: client)
        self.stories = StoriesAPI(client: client)
        self.settings = SettingsAPI(client: client)
        self.reports = ReportsAPI(client: client)
        self.devices = DevicesAPI(client: client)
        self.subscriptions = SubscriptionsAPI(client: client)
        self.gifts = GiftsAPI(client: client)
        self.uploads = UploadsAPI(client: client)
        self.feed = FeedAPI(client: client)
        self.follows = FollowsAPI(client: client)
        self.questions = QuestionsAPI(client: client)
        self.direct = DirectAPI(client: client)
        self.groups = GroupsAPI(client: client)
        self.catalog = CatalogAPI(client: client)
        self.games = GamesAPI(client: client)
        self.ratings = RatingsAPI(client: client)
        self.comments = CommentsAPI(client: client)
        self.library = LibraryAPI(client: client)
        self.rooms = RoomsAPI(client: client)
        self.invites = InvitesAPI(client: client)
        self.build = BuildAPI(client: client)
        self.builder = BuilderAPI(client: client)
        self.agents = AgentsAPI(client: client)
        self.crew = CrewAPI(client: client)
    }
}
