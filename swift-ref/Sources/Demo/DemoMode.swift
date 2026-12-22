import Foundation
import UIKit

/// Screenshot / demo harness. When the app is launched with `--demo` (DEBUG
/// only), the network layer is short-circuited to canned fixtures and the app
/// boots straight into a signed-in session, so the REAL SwiftUI renders with
/// representative content for App Store captures — no backend, no login.
///
/// `ONVO_DEMO_SCREEN` selects the screen to land on (timeline | discover | inbox
/// | notifications | profile | dm | story | plus). Entirely inert in Release.
enum DemoMode {
    static let isActive: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--demo")
        #else
        return false
        #endif
    }()

    static var screen: String {
        ProcessInfo.processInfo.environment["ONVO_DEMO_SCREEN"] ?? "timeline"
    }
}

// MARK: - Canned transport

/// Intercepts every `APIClient` request (its `URLSession` installs this in demo
/// mode) and answers with a fixture keyed by path. The same protocol is installed
/// on the image session (`ImageLoader.session`) so a story's `image_url` resolves
/// to a generated gradient instead of hanging on an unreachable host — avatars
/// keep using nil URLs and fall back to the initials gradient.
final class DemoURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        guard DemoMode.isActive else { return false }
        let host = request.url?.host ?? ""
        // Intercept the onvo API + our generated story media. Everything else —
        // real avatar/guest photo CDNs (randomuser, gravatar) — passes through to
        // the network so genuine user images render in the captures.
        return host == OnvoConfig.apiBaseURL.host || host == "demo.onvo.local"
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        // Image request (story media) → return a generated portrait gradient PNG.
        if url.host == "demo.onvo.local" || Self.isImagePath(url.path) {
            let caption = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "cap" }?.value
            let png = DemoImage.story(caption: caption)
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "image/png"])!
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: png)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        // baseURL path is "/v3"; reduce "/v3/auth/status" → "auth/status".
        var path = url.path
        if path.hasPrefix("/v3/") { path.removeFirst(4) } else if path.hasPrefix("/") { path.removeFirst() }
        let (body, status) = DemoFixtures.response(forPath: path, query: url.query)
        let resp = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func isImagePath(_ path: String) -> Bool {
        let p = path.lowercased()
        return p.hasSuffix(".png") || p.hasSuffix(".jpg") || p.hasSuffix(".jpeg") || p.hasSuffix(".webp")
    }
}

// MARK: - Generated media

/// Draws stand-in story media so the full-screen viewer renders a real,
/// designed-looking 9:16 image in demo mode (no bundled photo, no network).
enum DemoImage {
    static func story(caption: String?, size: CGSize = CGSize(width: 1080, height: 2346)) -> Data {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.pngData { ctx in
            let c = ctx.cgContext
            // Diagonal brand gradient: violet → magenta → coral.
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = [
                UIColor(red: 0.43, green: 0.24, blue: 0.96, alpha: 1).cgColor,  // #6D3DF5
                UIColor(red: 0.56, green: 0.22, blue: 0.86, alpha: 1).cgColor,
                UIColor(red: 0.93, green: 0.37, blue: 0.55, alpha: 1).cgColor,  // warm coral
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) {
                c.drawLinearGradient(gradient, start: .zero,
                                     end: CGPoint(x: size.width, y: size.height), options: [])
            }
            // Soft luminous blobs for depth.
            for (cx, cy, r, a) in [(0.18, 0.20, 0.42, 0.22), (0.86, 0.30, 0.30, 0.16),
                                   (0.70, 0.82, 0.50, 0.14)] {
                let rect = CGRect(x: size.width * (cx - r), y: size.height * (cy - r * size.width / size.height),
                                  width: size.width * r * 2, height: size.width * r * 2)
                c.setFillColor(UIColor.white.withAlphaComponent(a).cgColor)
                c.fillEllipse(in: rect)
            }
            // Caption near the lower third.
            let text = (caption?.isEmpty == false ? caption! : "the new build is live ✨")
            let para = NSMutableParagraphStyle(); para.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 96, weight: .bold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: para,
                .shadow: { let s = NSShadow(); s.shadowColor = UIColor.black.withAlphaComponent(0.35)
                           s.shadowBlurRadius = 24; s.shadowOffset = CGSize(width: 0, height: 4); return s }(),
            ]
            let inset: CGFloat = 110
            let bounds = CGRect(x: inset, y: size.height * 0.58,
                                width: size.width - inset * 2, height: size.height * 0.34)
            (text as NSString).draw(with: bounds, options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
        }
    }
}

// MARK: - Fixtures

enum DemoFixtures {
    /// ISO8601 timestamp `seconds` in the past — so relative labels read "12m", "2h".
    private static func ago(_ seconds: TimeInterval) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]
        return f.string(from: Date().addingTimeInterval(-seconds))
    }
    private static func data(_ s: String) -> (Data, Int) { (Data(s.utf8), 200) }

    static func response(forPath path: String, query: String?) -> (Data, Int) {
        switch true {
        case path == "auth/status":          return data(status)
        case path == "feed/home", path == "posts": return data(feed)
        case path == "stories":              return data(stories)
        case path.hasPrefix("stories/") && path.hasSuffix("/comments"): return data(emptyArray)
        case path.hasPrefix("stories/"):     return data(singleStory)
        case path == "posts/inbox":          return data(inbox)
        case path == "posts/sent", path == "posts/bookmarks": return data(emptyPage)
        case path == "users/suggested", path == "users/search": return data(suggested)
        case path.hasPrefix("users/follows/"): return data(emptyArray)
        case path.hasPrefix("users/") && path.hasSuffix("/posts"): return data(userPosts)
        case path.hasPrefix("users/"):       return data(profile)
        case path == "notifications":        return data(notifications)
        case path == "subscriptions/me":     return data(plusStatus)
        case path == "dms":                  return data(conversations)
        case path.hasPrefix("dms/"):         return data(dmThread)
        case path == "settings":             return data(settings)
        default:                             return data(#"{"data":{"ok":true}}"#)
        }
    }

    // The signed-in user.
    private static var status: String { """
    {"data":{
      "user":{"id":"1","username":"maya","display_name":"Maya Adeyemi","avatar_url":"\(avatar("maya"))","is_verified":true,"email_verified":true,"plus_active":false},
      "counts":{"unread_notifications":3,"unread_messages":4,"pending_inbox":4},
      "vuse":"demo","guest_avatar_url":"\(guestAvatar)"}}
    """ }

    private static func author(_ id: String, _ u: String, _ name: String, _ verified: Bool = false, _ bio: String? = nil) -> String {
        let bioJSON = bio.map { "\"\($0)\"" } ?? "null"
        return "{\"id\":\"\(id)\",\"username\":\"\(u)\",\"display_name\":\"\(name)\",\"avatar_url\":\"\(avatar(u))\",\"is_verified\":\(verified),\"bio\":\(bioJSON)}"
    }

    /// A stable stock portrait per username so avatars render REAL photos — the
    /// demo `URLProtocol` lets randomuser.me reach the network (see `canInit`).
    /// Unmapped users fall back to a generic portrait.
    static func avatar(_ username: String) -> String {
        let base = "https://randomuser.me/api/portraits"
        let map: [String: String] = [
            "maya": "\(base)/women/68.jpg",
            "noah": "\(base)/men/32.jpg",
            "sara_r": "\(base)/women/65.jpg",
            "devp": "\(base)/men/45.jpg",
            "lina": "\(base)/women/44.jpg",
            "theo": "\(base)/men/55.jpg",
            "aria": "\(base)/women/90.jpg",
            "sol": "\(base)/men/22.jpg",
            "imani": "\(base)/women/33.jpg",
            "theo2": "\(base)/men/76.jpg",
            "priya": "\(base)/women/12.jpg",
            "marco": "\(base)/men/19.jpg",
            "yuki": "\(base)/women/79.jpg",
            "hana": "\(base)/women/57.jpg",
            "ada": "\(base)/women/85.jpg",
            "noahb": "\(base)/men/91.jpg",
        ]
        return map[username] ?? "\(base)/lego/1.jpg"
    }

    /// The API-declared anonymous "ONVO Guest" avatar (mirrors the server's
    /// `GUEST_AVATAR_URL` default) so the guest face is the real API image, not a
    /// local placeholder.
    static let guestAvatar = "https://www.gravatar.com/avatar/00000000000000000000000000000000?d=mp&f=y&s=240"

    // Home timeline: a mix of authored posts + one Q→A card.
    private static var feed: String { """
    {"data":{"items":[
      {"id":"101","post_id":"101","body":"the new liquid glass timeline is unreal — everything just floats 🫧","is_anonymous":false,"is_reply":false,"author":\(author("2","noah","Noah Carter",true)),"counts":{"likes":312,"reposts":41,"replies":18,"bookmarks":12},"viewer":{"liked":true,"bookmarked":false,"reposted":false},"created_at":"\(ago(2*3600))"},
      {"id":"102","post_id":"102","body":"consistency beats motivation, every time. show up on the boring days and the rest follows.","is_anonymous":false,"is_reply":false,"author":\(author("3","sara_r","Sara Rahman",true)),"question":{"id":"1002","body":"best advice you'd give your younger self?","created_at":"\(ago(3*3600))","sender_vuse":"anon","is_anonymous":true},"counts":{"likes":128,"reposts":12,"replies":9},"viewer":{},"created_at":"\(ago(3*3600))"},
      {"id":"103","post_id":"103","body":"shipped my side project tonight. small wins still count ✨","is_anonymous":false,"is_reply":false,"author":\(author("4","devp","Dev Patel")),"counts":{"likes":204,"reposts":19,"replies":31},"viewer":{},"created_at":"\(ago(5*3600))"},
      {"id":"104","post_id":"104","body":"morning walk, then back to building. the good internet still exists here 🌐","is_anonymous":false,"is_reply":false,"author":\(author("5","lina","Lina Park",true)),"counts":{"likes":88,"reposts":7,"replies":12},"viewer":{},"created_at":"\(ago(7*3600))"},
      {"id":"105","post_id":"105","body":"asked you all anything and the answers landed right here. love this place.","is_anonymous":false,"is_reply":false,"author":\(author("6","theo","Theo Larsson")),"counts":{"likes":61,"reposts":4,"replies":8},"viewer":{},"created_at":"\(ago(9*3600))"}
    ],"next_cursor":null,"has_more":false}}
    """ }

    // Story tray (the row renders avatars + rings; image_url is unused there).
    private static var stories: String {
        let s = [("2","noah","Noah"),("5","lina","Lina"),("7","aria","Aria"),("8","sol","Sol"),("3","sara_r","Sara"),("10","imani","Imani")]
            .enumerated().map { i, t in
                "{\"id\":\"\(i+1)\",\"user_id\":\"\(t.0)\",\"username\":\"\(t.1)\",\"display_name\":\"\(t.2)\",\"avatar_url\":\"\(avatar(t.1))\",\"image_url\":\"\",\"created_at\":\"\(ago(Double(i+1)*1800))\",\"likes_count\":\(20-i),\"viewers_count\":\(60-i*5),\"liked\":false,\"seen\":\(i>2)}"
            }.joined(separator: ",")
        return "{\"data\":[\(s)],\"meta\":{\"cursor\":null,\"has_more\":false}}"
    }

    private static var suggested: String {
        let ppl = [
            ("10","imani","Imani Cole",true,"Designer · building in the open"),
            ("11","theo2","Theo Larsson",false,"Photographer & coffee snob ☕"),
            ("12","priya","Priya Nair",true,"Writing about tech & calm software"),
            ("13","marco","Marco Ruiz",false,"Indie dev. Shipping weird apps."),
            ("14","yuki","Yuki Tanaka",true,"Illustrator. Tiny worlds."),
            ("15","hana","Hana Wolfe",false,"Runner, reader, occasional poet"),
            ("16","ada","Ada Okoye",true,"Founder · fintech for everyone"),
            ("17","noahb","Noah Berg",false,"Music producer. Late nights 🎧"),
        ].map { author($0.0, $0.1, $0.2, $0.3, $0.4) }.joined(separator: ",")
        return "{\"data\":[\(ppl)]}"
    }

    // Anonymous inbox questions.
    private static var inbox: String { """
    {"data":{"items":[
      {"id":"201","body":"what's a song you have on repeat right now?","is_anonymous":true,"is_reply":false,"is_seen":false,"sender_vuse":"a1b2c3","sender_hint":{"state":"locked"},"counts":{},"viewer":{},"created_at":"\(ago(12*60))"},
      {"id":"202","body":"biggest lesson you learned this year?","is_anonymous":true,"is_reply":false,"is_seen":false,"sender_vuse":"d4e5f6","sender_hint":{"state":"locked"},"counts":{},"viewer":{},"created_at":"\(ago(58*60))"},
      {"id":"203","body":"favourite place you've ever travelled to? 🌍","is_anonymous":true,"is_reply":false,"is_seen":true,"sender_vuse":"g7h8i9","sender_hint":{"state":"locked"},"counts":{},"viewer":{},"created_at":"\(ago(3*3600))"},
      {"id":"204","body":"coffee or tea — and how do you take it?","is_anonymous":true,"is_reply":false,"is_seen":true,"sender_vuse":"j0k1l2","sender_hint":{"state":"locked"},"counts":{},"viewer":{},"created_at":"\(ago(5*3600))"}
    ],"next_cursor":null,"has_more":false}}
    """ }

    private static var notifications: String { """
    {"data":{"items":[
      {"id":"301","type":"like","state":"unread","actor_id":"2","target_id":"101","actors":[{"id":"2","name":"Noah Carter","avatar_url":"\(avatar("noah"))"},{"id":"5","name":"Lina Park","avatar_url":"\(avatar("lina"))"}],"actor_count":12,"payload":{"target_preview":"the new liquid glass timeline is unreal"},"created_at":"\(ago(18*60))"},
      {"id":"302","type":"follow","state":"unread","actor_id":"10","actors":[{"id":"10","name":"Imani Cole","avatar_url":"\(avatar("imani"))"}],"actor_count":1,"created_at":"\(ago(50*60))"},
      {"id":"303","type":"reply","state":"unread","actor_id":"3","target_id":"102","actors":[{"id":"3","name":"Sara Rahman","avatar_url":"\(avatar("sara_r"))"}],"actor_count":1,"payload":{"target_preview":"consistency beats motivation, every time."},"created_at":"\(ago(2*3600))"},
      {"id":"304","type":"repost","state":"read","actor_id":"4","target_id":"103","actors":[{"id":"4","name":"Dev Patel","avatar_url":"\(avatar("devp"))"}],"actor_count":3,"payload":{"target_preview":"shipped my side project tonight"},"created_at":"\(ago(4*3600))"},
      {"id":"305","type":"question","state":"read","actor_id":null,"target_id":"201","actors":[],"actor_count":1,"created_at":"\(ago(6*3600))"}
    ],"next_cursor":null,"has_more":false}}
    """ }

    private static var profile: String { """
    {"data":{"id":"1","username":"maya","display_name":"Maya Adeyemi","avatar_url":"\(avatar("maya"))","is_verified":true,
      "bio":"Designer & builder. Liquid glass enthusiast 🫧  Ask me anything ↓","tagline":"Ask me anything","plus_active":false,
      "counts":{"followers":1284,"following":342,"posts":86},
      "viewer":{"is_following":false,"is_muted":false},
      "links":[{"id":"1","type":"ig","url":"https://instagram.com/maya"},{"id":"2","type":"gh","url":"https://github.com/maya"},{"id":"3","type":"tw","url":"https://x.com/maya"}]}}
    """ }

    private static var userPosts: String { """
    {"data":{"items":[
      {"id":"501","post_id":"501","body":"redesigned the whole feed around liquid glass this month. so happy with how it floats.","is_anonymous":false,"is_reply":false,"author":\(author("1","maya","Maya Adeyemi",true)),"counts":{"likes":420,"reposts":53,"replies":27},"viewer":{"liked":true},"created_at":"\(ago(6*3600))"},
      {"id":"502","post_id":"502","body":"design tip: motion should explain, not decorate. if it doesn't help you understand the change, cut it.","is_anonymous":false,"is_reply":false,"author":\(author("1","maya","Maya Adeyemi",true)),"counts":{"likes":233,"reposts":31,"replies":14},"viewer":{},"created_at":"\(ago(28*3600))"},
      {"id":"503","post_id":"503","body":"answering a few of your questions tonight ↓ drop one on my profile 💜","is_anonymous":false,"is_reply":false,"author":\(author("1","maya","Maya Adeyemi",true)),"counts":{"likes":98,"reposts":6,"replies":40},"viewer":{},"created_at":"\(ago(50*3600))"}
    ],"next_cursor":null,"has_more":false}}
    """ }

    private static var conversations: String { """
    {"data":{"items":[
      {"peer":\(author("2","noah","Noah Carter",true)),"last_message":{"id":"9","body":"you're the best 💜","created_at":"\(ago(60))","sender_id":"2","recipient_id":"1"},"unread":2},
      {"peer":\(author("3","sara_r","Sara Rahman",true)),"last_message":{"id":"8","body":"sent the draft over ✍️","created_at":"\(ago(2*3600))","sender_id":"3","recipient_id":"1"},"unread":1},
      {"peer":\(author("4","devp","Dev Patel")),"last_message":{"id":"7","body":"sounds good, talk tomorrow","created_at":"\(ago(26*3600))","sender_id":"1","recipient_id":"4"},"unread":0},
      {"peer":\(author("14","yuki","Yuki Tanaka",true)),"last_message":{"id":"6","body":"loved the illustration!","created_at":"\(ago(50*3600))","sender_id":"1","recipient_id":"14"},"unread":0}
    ],"next_cursor":null,"has_more":false}}
    """ }

    // Thread with peer id 2 (Noah). author.id == "1" → my bubble (trailing/brand).
    private static var dmThread: String { """
    {"data":{"items":[
      {"id":"401","body":"morning! did you see the new build?","author":\(author("2","noah","Noah Carter",true)),"counts":{},"viewer":{},"created_at":"\(ago(16*60))"},
      {"id":"402","body":"just opened it 👀","author":\(author("1","maya","Maya Adeyemi",true)),"counts":{},"viewer":{},"created_at":"\(ago(15*60))"},
      {"id":"403","body":"the glass tab bar is so smooth","author":\(author("2","noah","Noah Carter",true)),"counts":{},"viewer":{},"created_at":"\(ago(13*60))"},
      {"id":"404","body":"ikr — took forever to get right 😅","author":\(author("1","maya","Maya Adeyemi",true)),"counts":{},"viewer":{},"created_at":"\(ago(12*60))"},
      {"id":"405","body":"okay the liquid glass redesign is gorgeous 😍","author":\(author("2","noah","Noah Carter",true)),"counts":{},"viewer":{},"created_at":"\(ago(8*60))"},
      {"id":"406","body":"right?? it finally feels native","author":\(author("1","maya","Maya Adeyemi",true)),"counts":{},"viewer":{},"created_at":"\(ago(7*60))"},
      {"id":"407","body":"sending you a TestFlight link in a sec","author":\(author("1","maya","Maya Adeyemi",true)),"counts":{},"viewer":{},"created_at":"\(ago(3*60))"},
      {"id":"408","body":"you're the best 💜","author":\(author("2","noah","Noah Carter",true)),"counts":{},"viewer":{},"created_at":"\(ago(60))"}
    ],"next_cursor":null,"has_more":false}}
    """ }

    private static var singleStory: String { """
    {"data":{"id":"1","user_id":"2","username":"noah","display_name":"Noah Carter","avatar_url":"\(avatar("noah"))","image_url":"https://demo.onvo.local/story/1.png?cap=liquid%20glass%20everywhere%20%E2%9C%A8","caption":"liquid glass everywhere ✨","created_at":"\(ago(3600))","likes_count":18,"viewers_count":42,"liked":false,"seen":false}}
    """ }

    private static var plusStatus: String { #"{"data":{"plus_active":false}}"# }
    private static var settings: String { #"{"data":{"user":{"id":"1","username":"maya","is_verified":true},"plus_active":false,"preferences":{"notifications":{}},"links":[]}}"# }
    private static var emptyPage: String { #"{"data":{"items":[],"next_cursor":null,"has_more":false}}"# }
    private static var emptyArray: String { #"{"data":[],"meta":{"cursor":null,"has_more":false}}"# }
}
