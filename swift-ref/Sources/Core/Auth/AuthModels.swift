import Foundation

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
    }
    struct Counts: Decodable, Sendable, Equatable {
        var unreadNotifications: Int
        var pendingFollowRequests: Int?
        var notificationBadge: Int { unreadNotifications + (pendingFollowRequests ?? 0) }
        var unreadMessages: Int
        /// Pending inbox questions (received, not archived, not yet answered) —
        /// persists until you act on them. Optional so older backends that don't
        /// send it still decode; the badge then falls back to unseen messages.
        var pendingInbox: Int?
        /// Archived inbox + sent-question counts (optional so older backends decode).
        var archived: Int?
        var sent: Int?
        /// Inbox tab badge: the real count of inbox items.
        var inboxBadge: Int { pendingInbox ?? unreadMessages }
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
    let user: User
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

/// Generic `{ ok: true }` acknowledgement.
struct OKResponse: Decodable, Sendable { let ok: Bool }

/// `POST /auth/register/start` → deferred-registration handle.
struct RegistrationStart: Decodable, Sendable {
    let regToken: String
    let email: String
    let expiresIn: Int
}
