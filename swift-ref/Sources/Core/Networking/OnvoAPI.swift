import Foundation

/// The client API catalog facade — mirrors the web `lib/api` `api` object.
/// Every domain namespace wraps the shared `APIClient`.
struct OnvoAPI: Sendable {
    let client: APIClient
    let auth: AuthAPI
    let timeline: TimelineAPI
    let posts: PostsAPI
    let users: UsersAPI
    let follow: FollowAPI
    let engage: EngageAPI
    let messages: MessagesAPI
    let notifications: NotificationsAPI
    let stories: StoriesAPI
    let settings: SettingsAPI
    let dms: DMsAPI
    let reports: ReportsAPI
    let devices: DevicesAPI
    let subscriptions: SubscriptionsAPI
    let uploads: UploadsAPI

    init(client: APIClient) {
        self.client = client
        self.auth = AuthAPI(client: client)
        self.timeline = TimelineAPI(client: client)
        self.posts = PostsAPI(client: client)
        self.users = UsersAPI(client: client)
        self.follow = FollowAPI(client: client)
        self.engage = EngageAPI(client: client)
        self.messages = MessagesAPI(client: client)
        self.notifications = NotificationsAPI(client: client)
        self.stories = StoriesAPI(client: client)
        self.settings = SettingsAPI(client: client)
        self.dms = DMsAPI(client: client)
        self.reports = ReportsAPI(client: client)
        self.devices = DevicesAPI(client: client)
        self.subscriptions = SubscriptionsAPI(client: client)
        self.uploads = UploadsAPI(client: client)
    }
}
