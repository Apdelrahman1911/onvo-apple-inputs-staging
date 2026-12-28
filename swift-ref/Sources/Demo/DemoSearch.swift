#if DEBUG
import Foundation

/// Looks through a recorded list for what somebody typed, or for the games with these IDs.
struct DemoSearch {
    private let query: [String: String]

    init(_ query: [String: String]) { self.query = query }

    /// Nil when the request asks for the list as it is.
    func filter(_ body: Data, of path: String) -> Data? {
        let words = query["q"]?.trimmingCharacters(in: .whitespaces) ?? ""
        let games = query["games"].map { Set($0.split(separator: ",").map(String.init)) }
        guard !words.isEmpty || games != nil, var root = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else { return nil }
        func matches(_ row: [String: Any]) -> Bool {
            if let games { return (row["game"] as? String).map(games.contains) ?? false }
            if let kind = query["kind"], let other = row["kind"] as? String, kind != other { return false }
            return ["username", "display_name", "title", "artist", "game", "creator"].contains {
                (row[$0] as? String)?.range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
        if let rows = root["data"] as? [[String: Any]] {
            root["data"] = rows.filter(matches)
        } else if var page = root["data"] as? [String: Any], let rows = page["items"] as? [[String: Any]] {
            page["items"] = rows.filter(matches)
            root["data"] = page
        } else {
            return nil
        }
        return try? JSONSerialization.data(withJSONObject: root)
    }
}
#endif
