#if DEBUG
import Foundation

/// Projects for previews only. Nothing here asks a server.
@MainActor
enum ProjectSamples {
    static var board: ProjectBoard {
        let board = ProjectBoard(api: OnvoAPI(client: APIClient.shared), account: nil)
        for project in projects.reversed() { board.apply(project) }
        return board
    }

    static var model: ProjectModel { ProjectModel("night-shift", board: board) }

    private static var projects: [Project] {
        [draft("night-shift", "Night Shift", latest: 3, extra: #","play_link":{"id":"link_0","version":2,"guests":true},"draft_changed":true"#),
         draft("coastline", "Coastline", latest: 5, live: 5),
         draft("dusk-surfer", "Dusk Surfer, the Long Way Home", latest: 0),
         draft("quiet-builders", "بناة الهدوء", latest: 1)].compactMap { $0.map(Project.init) }
    }

    private static func draft(_ id: String, _ title: String, latest: Int, live: Int? = nil, extra: String = "") -> GameDraft? {
        let json = """
        {"game":"\(id)","title":"\(title)","description":"Keep the kitchen running until sunrise.","category":"party","online":true,
         "min_players":1,"capacity":8,"guests":true,"latest":\(latest),"live":\(live.map(String.init) ?? "null"),
         "updated_at":"2026-12-24T21:00:00.000Z"\(extra)}
        """
        return try? JSONDecoder().decode(GameDraft.self, from: Data(json.utf8))
    }
}
#endif
