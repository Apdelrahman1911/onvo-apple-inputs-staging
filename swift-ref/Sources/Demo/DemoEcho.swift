#if DEBUG
import Foundation

/// Makes the recorded answer to a new message or comment belong to what was just written.
enum DemoEcho {
    private static let numbers = Counter()

    static func answer(_ body: Data, to request: URLRequest) -> Data {
        guard request.httpMethod == "POST", var root = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              var data = root["data"] as? [String: Any], let id = data["id"], let path = request.url?.path,
              ["/dms", "/messages", "/comments", "/replies"].contains(where: path.hasSuffix) else { return body }
        // Two messages with one ID would count as the same.
        let number = numbers.next()
        data["id"] = id is String ? String(number) as Any : number
        let sent = request.demoBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        if data["body"] is String, let text = sent?["body"] as? String {
            data["body"] = text
            data["created_at"] = ISO8601DateFormatter.string(from: Date(), timeZone: .gmt, formatOptions: [.withInternetDateTime, .withFractionalSeconds])
        }
        if let card = sent?["media"] as? [String: Any], let game = card["id"] as? String {
            // Every recorded game is its first version. The app knows the name and the picture.
            var meta: [String: Any] = ["kind": card["kind"] as? String ?? "game", "shot": 0, "version": 1]
            meta["room_id"] = card["room_id"]
            data["media_type"] = "game"
            data["media"] = ["type": "game", "id": game, "meta": meta]
        }
        if data["author"] != nil, DemoMode.user != .member || sent?["is_anonymous"] as? Bool == true {
            data["author"] = ["id": "guest", "username": "onvo_guest", "display_name": "ONVO Guest"]
            data["is_anonymous"] = true
        }
        root["data"] = data
        return (try? JSONSerialization.data(withJSONObject: root)) ?? body
    }

    /// Far above every recorded ID.
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var last = 9000
        func next() -> Int { lock.withLock { last += 1; return last } }
    }
}
#endif
