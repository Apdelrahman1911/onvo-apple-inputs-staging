import Foundation

enum UsernameRules {
    static func isValid(_ value: String) -> Bool {
        value.range(of: #"^(?=[0-9_]*[A-Za-z])[A-Za-z0-9_]{2,30}\z"#, options: .regularExpression) != nil
    }
}

/// `POST /auth/login | register | refresh | apple | …` response. The full
/// signed-in token set.
struct TokenPair: Decodable, Sendable {
    let accessToken: String
    let refreshToken: String
    let tokenType: String       // always "Bearer"
    let expiresIn: Int          // seconds (access TTL, ~900)
    let vuse: String
}

/// `POST /auth/token` response — an anonymous "ONVO Guest" session. Note the
/// reduced shape: a single `token` and a `vuse`, with NO refresh token.
struct AnonToken: Decodable, Sendable {
    let token: String
    let vuse: String
}

/// `GET /auth/status` — the cheap app-shell poll: current identity + badges.
struct Status: Decodable, Sendable, Equatable {
    struct User: Decodable, Sendable, Equatable {
        let id: String
        let username: String?
        let displayName: String?
        let avatarUrl: String?
        let isVerified: Bool
        let emailVerified: Bool
        let plusActive: Bool
        var profileSetupRequired: Bool?
        /// False for an account that a purchase opened, until a way to sign in is added.
        var hasLogin: Bool?
    }
    struct Counts: Decodable, Sendable, Equatable {
        var unreadNotifications: Int
        var pendingFollowRequests: Int?
        var notificationBadge: Int { unreadNotifications + (pendingFollowRequests ?? 0) }
        /// Unseen questions with the unread messages of chats and groups that are not muted.
        var unreadMessages: Int
        /// Questions that wait for an answer, seen or not.
        var pendingInbox: Int?
        var archived: Int?
        var sent: Int?
        var inboxBadge: Int { unreadMessages }
    }
    /// Server-driven webview modal the app opens once (deduped by `id`). Null
    /// when there's no active modal for this user. The API targets it to one user
    /// or all users; the client just opens whatever it's handed.
    /// The app is intentionally dumb here: it shows whatever modal the API hands
    /// it and reports back that it showed it. The API owns ALL the logic — who
    /// sees it and how many times — and simply stops sending it once done.
    struct WebModal: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let url: String
        let title: String?
        /// Render a header bar (with the title) atop the sheet.
        let showHeader: Bool?
        /// Hide the app's close button — only the web page closes/reveals it via
        /// the `window.onvo` JS bridge.
        let manualClose: Bool?
        /// Seconds before the close button auto-appears behind a circular
        /// countdown (Google-ads style). 0 = closable immediately.
        let showCloseAfter: Int?
        /// `fullscreen` covers everything, `modal` is a sheet.
        var presentation: String?
        /// How often it may be shown. The server counts for members, and the app for guests.
        var maxImpressions: Int?

        var fillsScreen: Bool { presentation == "fullscreen" }
        var address: URL? { URL(string: url).flatMap { ["https", "http"].contains($0.scheme?.lowercased()) ? $0 : nil } }
    }
    /// Server-driven native dialog (alert) the app shows once (deduped by `id`),
    /// mirroring `WebModal` but rendered natively: a title + `body`, one action
    /// button (`buttonLabel` opening `buttonUrl`), and `dismissible` deciding
    /// whether a "not now" option appears. The server owns who sees it, the cap,
    /// and any version gating (e.g. "update available"); the app just shows it.
    struct AppDialog: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let title: String?
        let body: String?
        let buttonLabel: String?
        let buttonUrl: String?
        let dismissible: Bool?
    }
    var user: User
    var counts: Counts
    let vuse: String
    /// General app constant: the image for every anonymous "ONVO Guest" asker,
    /// declared once by the API (identified users use their own `avatarUrl`).
    /// Optional so the app still decodes against an older backend.
    var guestAvatarUrl: String?
    /// Optional so older backends still decode.
    var webModal: WebModal?
    /// Server-driven native dialog (alert). Optional so older backends still decode.
    var dialog: AppDialog?
}

/// `POST /auth/exists` → `{ exists }`.
struct ExistsResponse: Decodable, Sendable { let exists: Bool }

/// `POST /auth/register/start` → deferred-registration handle.
struct RegistrationStart: Decodable, Sendable {
    let regToken: String
    let email: String
    let expiresIn: Int
}
