#if DEBUG
import Foundation

/// Stories for previews.
enum StorySamples {
    static let stories: [Story] = [
        row(1, "ava", "Ava Stone", "on tour"), row(2, "kenji", "Kenji Watanabe", "Morning walk before the city wakes up"),
        row(3, "sana", "Sana Haddad", nil),
    ].compactMap { $0 }

    private static func row(_ id: Int, _ username: String, _ name: String, _ caption: String?) -> Story? {
        let now = Date()
        let dates = ISO8601DateFormatter()
        var fields: [String: Any] = [
            "id": "\(id)", "userId": "\(id + 10)", "username": username, "displayName": name, "likesCount": 12 * id, "viewersCount": 51,
            "createdAt": dates.string(from: now.addingTimeInterval(-3600 * Double(id))),
            "expiresAt": dates.string(from: now.addingTimeInterval(3600 * 20)),
        ]
        fields["caption"] = caption
        return (try? JSONSerialization.data(withJSONObject: fields)).flatMap { try? JSONDecoder().decode(Story.self, from: $0) }
    }

    @MainActor static func tray(_ api: OnvoAPI) -> StoryTray {
        let tray = StoryTray(api: api)
        tray.preview(stories)
        return tray
    }
}

extension StoryTray {
    func preview(_ items: [Story]) { show(items) }
}
#endif
