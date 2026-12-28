#if DEBUG
import UIKit
import UserNotifications

/// `-demo.push`: notifications as the server sends them, a few seconds later. They go through the same code that the
/// extension runs, because the simulator does not start that one for a push of its own.
@MainActor
enum DemoPushes {
    static func send(in app: AppModel) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else { return }
        let alert = PushAlert(load: { url in
            guard let target = ImageTarget(size: CGSize(width: 400, height: 400), scale: 1) else { return nil }
            return try? await ImagePipeline.shared.image(for: ImageRequest(url: url, target: target)).image.jpegData(compressionQuality: 0.9)
        }, language: L.shared.locale)
        let cover = try? await app.api.games.card(DemoMode.game)
        let title = cover?.title ?? ""
        let pushes: [(person: String, type: String, kind: String?, subtitle: String, body: String, thread: String, category: String, extra: [String: Any])] = [
            ("sana", "follow", nil, "", "Started following you", "follows", "follow", ["say": ["body": ["key": "follow"]]]),
            ("kenji", "like", nil, "Liked your post", "three laps in the rain, zero crashes", "post-1", "", ["say": ["subtitle": ["key": "like"]]]),
            ("leo", "message", "group", "Friday crew", "race night. 9:30, don’t be late", "group-1", "message", ["group": "Friday crew"]),
            ("maya", "message", "dm", "Invited you to a room in \(title)", "two seats left", "dm-2", "message",
             ["say": ["subtitle": ["key": "room", "title": title]], "image": cover?.cover ?? ""]),
        ]
        for (index, push) in pushes.enumerated() {
            guard let person = try? await app.api.users.profile(idOrUsername: push.person).author else { continue }
            let content = UNMutableNotificationContent()
            (content.title, content.subtitle, content.body) = (person.name, push.subtitle, push.body)
            (content.threadIdentifier, content.categoryIdentifier, content.sound) = (push.thread, push.category, .default)
            content.userInfo = ["type": push.type, "kind": push.kind ?? "", "actor_id": person.id, "target_id": "1",
                                "onvo": push.extra.merging(["name": person.name, "avatar": person.avatarUrl ?? ""]) { given, _ in given }]
            let dressed = await alert.dress(content)
            print("demo push:", dressed.title, "|", dressed.subtitle, "|", dressed.body, "|", dressed.attachments.count)
            try? await center.add(UNNotificationRequest(identifier: "demo-\(index)", content: dressed,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 6 + Double(index) * 1.5, repeats: false)))
        }
    }
}
#endif
