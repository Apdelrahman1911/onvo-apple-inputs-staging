import Foundation

/// Screens that are pushed on the stack of a tab, or inside a sheet with its own stack.
enum Route: Hashable {
    // People and posts
    case thread(postId: String, messageId: String? = nil)
    case profile(ProfileTarget)
    case people(PeopleList)
    case category(slug: String)
    case search
    case bookmarks
    case notifications
    case followRequests

    // Games
    case game(GameTarget)
    case gameReplies(GameTarget)
    case genre(GameCategory)
    /// The room directory, for one game or for all of them.
    case rooms(GameTarget?)
    case library(AppLink.LibraryShelf)

    // Messages
    case direct(ChatPeer)
    case group(id: String)
    case groupInfo(id: String)
    case question(messageId: String)
    /// Archived questions, or the ones this person asked.
    case inboxShelf(AppLink.InboxShelf)

    // Build
    /// The own games.
    case projects
    /// How all own games are doing.
    case analytics
    /// Every chat with the AI that builds games.
    case buildChats
    case buildChat(id: String)
    case project(ProjectTarget)

    case settings(AppLink.SettingsSection?)

    enum PeopleList: Hashable {
        case followers(username: String)
        case following(username: String)
    }

    static func profile(username: String) -> Route { .profile(ProfileTarget(handle: username)) }
    static func profile(_ author: Author) -> Route { .profile(ProfileTarget(handle: author.username, author: author)) }
}
