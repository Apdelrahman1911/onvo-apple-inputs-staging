#if DEBUG
import Foundation
import os

/// The recorded answers of `Tests/DemoData`, made by `scripts/record-demo.mjs` and `scripts/demo/polish.mjs`.
final class DemoServer: @unchecked Sendable {
    struct Answer {
        var status = 200
        var type = "application/json"
        var body: Data
    }

    static let shared = DemoServer(folder: Bundle.main.url(forResource: "DemoData", withExtension: nil))

    private struct Index: Decodable {
        struct Entry: Decodable { let file: String; let status: Int }
        let recorded_at: String
        let requests: [String: Entry]
    }

    private struct Recording {
        let query: [String: String]
        let entry: Index.Entry
    }

    private let folder: URL?
    /// By path, because the app may ask with other limits than the recording.
    private let recordings: [String: [Recording]]
    /// By the ID of a person.
    private let usernames: [String: String]
    private let images: [String: Index.Entry]
    private let writes: [String: Answer]
    private let uploads = DemoUploads()
    /// Moves every date, so that the newest post is as new as it was on the day of the recording.
    private let shift: TimeInterval
    private let log = Logger(subsystem: "me.onvo.app", category: "demo")

    init(folder: URL?) {
        self.folder = folder
        let data = folder.flatMap { try? Data(contentsOf: $0.appendingPathComponent("index.json")) } ?? Data()
        let index = try? JSONDecoder().decode(Index.self, from: data)
        var recordings: [String: [Recording]] = [:]
        var images: [String: Index.Entry] = [:]
        for (address, entry) in index?.requests ?? [:] {
            if address.hasPrefix("image:") {
                images[String(address.dropFirst(6))] = entry
            } else if let parts = URLComponents(string: address) {
                recordings[parts.path, default: []].append(Recording(query: Self.query(parts), entry: entry))
            }
        }
        self.recordings = recordings
        usernames = Self.usernames(recordings, in: folder)
        self.images = images
        shift = index.flatMap { Self.date($0.recorded_at) }.map { Date().timeIntervalSince($0) } ?? 0

        let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        writes = (raw?["writes"] as? [String: [String: Any]] ?? [:]).compactMapValues { write in
            guard let body = write["body"], let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
            return Answer(status: write["status"] as? Int ?? 200, body: data)
        }
    }

    func answer(_ request: URLRequest) -> Answer {
        guard let url = request.url, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return missing("no address") }
        if let upload = uploads.answer(request, path: parts.path) { return upload }
        if let image = images[parts.path] {
            return file("images/" + image.file).map { Answer(type: "image/webp", body: $0) } ?? missing(parts.path)
        }
        var path = parts.path
        if let base = OnvoConfig.apiBaseURL.path.nonEmpty, path.hasPrefix(base) { path.removeFirst(base.count) }
        if !path.hasPrefix("/") { path = "/" + path }
        let method = request.httpMethod ?? "GET"
        return method == "GET" ? read(path, Self.query(parts)) : write(method, path, request)
    }

    /// The script of a game: one made for the demo, or the recorded one.
    func game(_ id: String) -> Data? {
        guard id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return nil }
        return file("games/\(id).js") ?? recordings["/game/\(id)/game.js"]?.first.flatMap { file("responses/" + $0.entry.file) }
    }

    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    /// The `data` of a recorded answer.
    func value<Value: Decodable>(_ path: String) throws -> Value {
        try JSONDecoder().decode(Envelope<Value>.self, from: read(path, [:]).body).data
    }

    // MARK: Reading

    private func read(_ path: String, _ query: [String: String]) -> Answer {
        // The recordings are older than businesses.
        if path.hasSuffix("/affiliates") { return read("/users/suggested", [:]) }
        if path == "/crew" { return crew() }
        if path == "/events/stream" || path.hasSuffix("/updates") { return Answer(type: "text/event-stream", body: Data("event: ready\ndata: {}\nid: 1\n\n".utf8)) }
        guard let known = recordings[path] ?? recordings[named(path)] ?? shape(of: path, in: recordings.keys).flatMap({ recordings[$0] }) else {
            return missing("GET " + path)
        }
        if path == "/posts", query["media_type"] == "game", query["cursor"] == nil { return gamePosts() }
        if path == "/subscriptions/me", [.free, .soon].contains(DemoMode.plan) {
            let creator = DemoMode.plan == .free ? #","creator_monthly","creator_annual""# : ""
            return Answer(body: Data(##"{"data":{"plus_active":false,"apple_available":true,"apple_plans":["plus_monthly","plus_annual"\##(creator)],"apple_gifts":[1,3,6,12],"story_limit":1,"story_max_days":1}}"##.utf8))
        }
        if DemoMode.scenario == .error, path != "/auth/status" {
            return Answer(status: 503, body: Data(#"{"error":{"code":"unavailable","message":"demo"}}"#.utf8))
        }
        // A recording of the archive or of one creator is no answer to a request that did not ask for it.
        let fitting = known.filter { other in Self.decisive.allSatisfy { other.query[$0] == nil || other.query[$0] == query[$0] } }
        let best = (fitting.isEmpty ? known : fitting).max { score($0, query) < score($1, query) }
        guard let best, let body = file("responses/" + best.entry.file) else { return missing("GET " + path) }
        // Without a recording for them there is nothing to show. `DemoSearch` picks games by their IDs.
        let isOther = Self.decisive.contains { $0 != "games" && query[$0] != nil && query[$0] != "0" && best.query[$0] != query[$0] }
        let isQuiet = DemoMode.scenario == .quiet && path.hasPrefix("/games/rooms")
        if isOther || isQuiet || DemoMode.scenario == .empty, let empty = emptied(body) { return Answer(body: empty) }
        if let found = DemoSearch(query).filter(body, of: path) { return Answer(body: moved(found)) }
        return Answer(status: best.entry.status, body: moved(withBusiness(withTheme(DemoMode.plan == .creator ? asCreator(body) : body, path))))
    }

    /// The recordings are older than the themes of chats.
    private func withTheme(_ body: Data, _ path: String) -> Data {
        if DemoMode.pins > 0, path == "/games" { return withPins(body) }
        if DemoMode.crew == .asked, path == "/notifications", let list = text(of: body) {
            let kenji = #"{"id":"7","username":"kenji","name":"Kenji Works","badges":["crew"],"avatar_url":"https://demo.onvo.local/cdn/static/demo/profile/kenji.webp#business"}"#
            let asked = #"{"id":"901","type":"system","state":"unread","destination":{"type":"profile","username":"kenji"},"actor_id":"7","target_id":null,"actors":[\#(kenji)],"actor_count":1,"payload":{"kind":"crew_invite"},"created_at":"2026-12-24T22:20:51.000Z","updated_at":"2026-12-24T22:20:51.000Z"},"#
            return Data(list.replacingOccurrences(of: #""items":["#, with: #""items":["# + asked).utf8)
        }
        guard let theme = DemoMode.theme, path.hasPrefix("/dms/") || path.hasPrefix("/groups/") else { return body }
        return Data(String(decoding: body, as: UTF8.self).replacingOccurrences(of: #""muted":"#, with: #""theme":"\#(theme)","muted":"#).utf8)
    }

    /// The first game of a list is pinned. Where one creator has a single game, others are theirs as well.
    private func withPins(_ body: Data) -> Data {
        guard var root = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any], var data = root["data"] as? [String: Any],
              var items = data["items"] as? [[String: Any]], let first = items.first else { return body }
        items.removeAll { $0["creator"] as? String != first["creator"] as? String }
        if DemoMode.pins > items.count, let all = (try? JSONSerialization.jsonObject(with: read("/games/library", [:]).body)) as? [String: Any],
           let more = (all["data"] as? [String: Any])?["items"] as? [[String: Any]] {
            items += more.filter { $0["game"] as? String != first["game"] as? String }.prefix(4).map {
                $0.merging(["creator": first["creator"] ?? "", "creator_profile": first["creator_profile"] ?? [:]]) { $1 }
            }
        }
        let notes = DemoMode.pins == 1 ? [""] : ["New level is out, beat my score", "Made in one weekend", ""]
        for index in 0..<min(DemoMode.pins, notes.count, items.count) {
            items[index]["pinned"] = true
            items[index]["pin_note"] = notes[index]
        }
        data["items"] = items
        root["data"] = data
        return (try? JSONSerialization.data(withJSONObject: root)) ?? body
    }

    private func text(of body: Data) -> String? { String(data: body, encoding: .utf8) }

    /// The recordings are older than businesses.
    private func withBusiness(_ body: Data) -> Data {
        if DemoMode.crew != nil { return withCrew(body) }
        guard DemoMode.hasBusiness else { return body }
        let studio = #""affiliation":{"id":"900","username":"kenji","display_name":"Kenji Works","avatar_url":"https://demo.onvo.local/cdn/static/demo/profile/kenji.webp#business"}"#
        return Data(String(decoding: body, as: UTF8.self)
            .replacingOccurrences(of: #""username":"maya","#, with: #""username":"maya","# + studio + ",")
            .replacingOccurrences(of: #""username":"kenji","display_name":"Kenji Watanabe""#, with: #""username":"kenji","account_type":"business","display_name":"Kenji Works""#)
            .replacingOccurrences(of: "/kenji.webp\"", with: "/kenji.webp#business\"").utf8)
    }

    private func withCrew(_ body: Data) -> Data {
        let home = #""affiliation":{"id":"7","username":"kenji","display_name":"Kenji Works","avatar_url":"https://demo.onvo.local/cdn/static/demo/profile/kenji.webp#business"}"#
        var text = String(decoding: body, as: UTF8.self)
            .replacingOccurrences(of: #""username":"maya","#, with: #""username":"maya","# + home + ",")
            .replacingOccurrences(of: #""username":"kenji","display_name":"Kenji Watanabe""#, with: #""username":"kenji","badges":["crew"],"display_name":"Kenji Works""#)
            .replacingOccurrences(of: "/kenji.webp\"", with: "/kenji.webp#business\"")
        if DemoMode.crew == .lead {
            text = text.replacingOccurrences(of: #""username":"layla","#, with: #""username":"layla","badges":["crew"],"#)
                .replacingOccurrences(of: "/layla.webp\"", with: "/layla.webp#business\"")
        }
        if DemoMode.crew == .asked { text = text.replacingOccurrences(of: #""viewer":{"#, with: #""viewer":{"crew_invited":true,"#) }
        return Data(text.utf8)
    }

    /// Nobody recorded a crew. The people in it are those that are suggested anyway.
    private func crew() -> Answer {
        let data = (try? JSONSerialization.jsonObject(with: read("/users/suggested", [:]).body)) as? [String: Any]
        let people = (data?["data"] as? [[String: Any]] ?? []).filter { $0["username"] as? String != "kenji" }
        let leads = DemoMode.crew == .lead
        let answer: [String: Any] = [
            "may_lead": leads || DemoMode.crew == .new, "verified": false, "leads": leads, "crown": leads, "square": leads, "limit": 50,
            "members": leads ? Array(people.filter { $0["membership_badge"] != nil }.prefix(3)) : [],
            "invites": leads ? Array(people.filter { $0["membership_badge"] == nil }.prefix(1)) : [],
            "invitations": DemoMode.crew == .asked ? [["id": "7", "username": "kenji", "display_name": "Kenji Works", "is_verified": true, "badges": ["crew"],
                                                      "avatar_url": "https://demo.onvo.local/cdn/static/demo/profile/kenji.webp#business"]] : [],
        ]
        return Answer(body: (try? JSONSerialization.data(withJSONObject: ["data": answer])) ?? Data())
    }

    /// The recorded member has Plus.
    private func asCreator(_ body: Data) -> Data {
        Data(String(decoding: body, as: UTF8.self).replacingOccurrences(of: #""plan":"plus_annual""#, with: #""plan":"creator_annual""#)
            .replacingOccurrences(of: #","membership_badge":"plus"}}"#, with: #","membership_badge":"creator","creator_badge":"creator"}}"#).utf8)
    }

    /// Nobody recorded this feed. It is the home feed without the posts that share no game.
    private func gamePosts() -> Answer {
        let home = read("/feed/home", ["limit": "20"])
        guard var root = (try? JSONSerialization.jsonObject(with: home.body)) as? [String: Any], var data = root["data"] as? [String: Any],
              let items = data["items"] as? [[String: Any]] else { return home }
        data["items"] = items.filter { ($0["media"] as? [String: Any])?["type"] as? String == "game" }
        data["next_cursor"] = NSNull()
        data["has_more"] = false
        root["data"] = data
        return Answer(body: (try? JSONSerialization.data(withJSONObject: root)) ?? home.body)
    }

    /// The lists of a person are recorded under the username. The app asks with the ID, and the service takes both.
    private func named(_ path: String) -> String {
        var parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count > 3, parts[1] == "users", let name = usernames[parts[2]] else { return path }
        parts[2] = name
        return parts.joined(separator: "/")
    }

    private struct Person: Decodable { let id: String; let username: String }

    private static func usernames(_ recordings: [String: [Recording]], in folder: URL?) -> [String: String] {
        recordings.reduce(into: [:]) { names, known in
            guard known.key.hasPrefix("/users/"), known.key.split(separator: "/").count == 2, let entry = known.value.first?.entry,
                  let data = folder.flatMap({ try? Data(contentsOf: $0.appendingPathComponent("responses/" + entry.file)) }),
                  let person = try? JSONDecoder().decode(Envelope<Person>.self, from: data).data else { return }
            names[person.id] = person.username
        }
    }

    /// These change what a list holds.
    private static let decisive = ["filter", "cursor", "category", "offset", "creator", "games", "user_id", "story_id", "message_id", "archived"]

    private func score(_ recording: Recording, _ query: [String: String]) -> Int {
        // What decides about the list counts more than its length. A draw would be another list on every start.
        query.reduce(0) { $0 + (recording.query[$1.key] == $1.value ? Self.decisive.contains($1.key) ? 100 : 10 : 0) } - recording.query.filter { query[$0.key] == nil }.count
    }

    /// The same answer with nothing in its list, or nil when it is not a list.
    private func emptied(_ body: Data) -> Data? {
        guard var root = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else { return nil }
        if root["data"] is [Any] {
            root["data"] = [Any]()
        } else if let data = root["data"] as? [String: Any], data["sections"] is [Any] {
            root["data"] = ["sections": [Any]()]
        } else if var data = root["data"] as? [String: Any], data["items"] is [Any] {
            data["items"] = [Any]()
            if data["next_cursor"] != nil { data["next_cursor"] = NSNull() }
            if data["has_more"] != nil { data["has_more"] = false }
            if data["total"] != nil { data["total"] = 0 }
            root["data"] = data
        } else {
            return nil
        }
        return try? JSONSerialization.data(withJSONObject: root)
    }

    // MARK: Changing

    private func write(_ method: String, _ path: String, _ request: URLRequest) -> Answer {
        if path == "/crew/invites", let person = ((try? JSONSerialization.jsonObject(with: read("/users/suggested", [:]).body)) as? [String: Any])?["data"] as? [Any],
           let first = person.first, let body = try? JSONSerialization.data(withJSONObject: ["data": first]) { return Answer(body: body) }
        if path.hasSuffix("/theme") || path.hasPrefix("/crew/") { return Answer(body: Data(#"{"data":{"ok":true}}"#.utf8)) }
        if path == "/crew" { return crew() }
        if path.hasSuffix("/pin") { return Answer(body: Data(#"{"data":{"pinned":true}}"#.utf8)) }
        guard let answer = writes[method + " " + path] ?? shape(of: method + " " + path, in: writes.keys).flatMap({ writes[$0] }) else {
            return missing(method + " " + path)
        }
        return Answer(status: answer.status, body: DemoEcho.answer(moved(room(path, in: answer.body)), to: request))
    }

    /// The recorded address with the fewest stars that covers this one. A star stands for an ID or a name.
    private func shape(of address: String, in known: some Sequence<String>) -> String? {
        let parts = address.split(separator: "/")
        var best: (address: String, stars: Int)?
        for name in known where name.contains("*") {
            let other = name.split(separator: "/")
            guard other.count == parts.count, zip(other, parts).allSatisfy({ $0 == "*" || $0 == $1 }) else { continue }
            let stars = other.filter { $0 == "*" }.count
            if stars < best?.stars ?? .max { best = (name, stars) }
        }
        return best?.address
    }

    private func missing(_ what: String) -> Answer {
        log.error("Not recorded: \(what, privacy: .public)")
        return Answer(status: 501, body: Data(#"{"error":{"code":"demo_missing","message":"Not recorded"}}"#.utf8))
    }

    // MARK: Files and dates

    private func file(_ name: String) -> Data? { folder.flatMap { try? Data(contentsOf: $0.appendingPathComponent(name)) } }

    /// One room was recorded in full. For the others the facts of the public list are put over it.
    private func room(_ path: String, in body: Data) -> Data {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 5, parts[0] == "play", parts[2] == "rooms", parts[4] == "info",
              var root = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any], let full = root["data"] as? [String: Any],
              let list = (try? JSONSerialization.jsonObject(with: read("/games/rooms/directory", [:]).body)) as? [String: Any],
              let rows = list["data"] as? [[String: Any]],
              let found = rows.lazy.compactMap({ $0["room"] as? [String: Any] ?? $0 }).first(where: { $0["id"] as? String == parts[3] })
        else { return body }
        // What the list does not say is not so: approval belongs to the recorded room alone.
        let switches = full.filter { ($0.value as? Bool) != nil && $0.key.hasPrefix("requires") }.mapValues { _ in false as Any }
        root["data"] = full.merging(switches) { $1 }.merging(found) { $1 }
        return (try? JSONSerialization.data(withJSONObject: root)) ?? body
    }

    private func moved(_ body: Data) -> Data {
        guard shift > 60, let text = String(data: body, encoding: .utf8) else { return body }
        var result = ""
        var rest = text[...]
        while let match = rest.firstMatch(of: #/\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z/#) {
            result += rest[..<match.range.lowerBound]
            result += Self.date(String(match.output)).map { Self.dates.string(from: $0.addingTimeInterval(shift)) } ?? String(match.output)
            rest = rest[match.range.upperBound...]
        }
        return Data((result + rest).utf8)
    }

    private static let dates: ISO8601DateFormatter = {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return format
    }()

    private static func date(_ text: String) -> Date? { dates.date(from: text) }

    private static func query(_ parts: URLComponents) -> [String: String] {
        (parts.queryItems ?? []).reduce(into: [:]) { $0[$1.name] = $1.value ?? "" }
    }
}

private extension String {
    var nonEmpty: String? { isEmpty || self == "/" ? nil : self }
}
#endif
