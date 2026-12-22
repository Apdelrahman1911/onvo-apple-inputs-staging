import Foundation

/// Notifications (web `notifications.ts`). Raw DTOs are adapted to
/// `AppNotification`; unmapped types are dropped.
struct NotificationsAPI: Sendable {
    let client: APIClient

    func list(cursor: String? = nil, limit: Int = 30, filter: String? = nil) async throws -> (items: [AppNotification], nextCursor: String?, hasMore: Bool) {
        let page: Page<ApiNotification> = try await client.request(.get("notifications",
            query: ["cursor": cursor, "limit": String(limit), "filter": filter]))
        return (page.items.compactMap { $0.toNotification() }, page.nextCursor, page.hasMore)
    }

    func read(id: String) async throws {
        _ = try await client.send(.post("notifications/\(id)/read"))
    }
    /// Mute (or unmute) all future notifications about a specific post/target.
    func muteSource(targetId: String, unmute: Bool = false) async throws {
        _ = try await client.send(.post("notifications/mute",
            body: MuteBody(target_id: Int(targetId) ?? 0, action: unmute ? "unmute" : "mute")))
    }
    private struct MuteBody: Encodable { let target_id: Int; let action: String }
    func remove(id: String) async throws {
        _ = try await client.send(.delete("notifications/\(id)"))
    }
}

/// DMs (web `dms.ts`).
struct DMsAPI: Sendable {
    let client: APIClient

    func list(cursor: String? = nil, limit: Int = 30) async throws -> Page<Conversation> {
        try await client.request(.get("dms", query: ["cursor": cursor, "limit": String(limit)]))
    }
    func thread(userId: String, cursor: String? = nil, limit: Int = 30) async throws -> Page<DirectMessage> {
        try await client.request(.get("dms/\(userId)", query: ["cursor": cursor, "limit": String(limit)]))
    }
    func send(recipient: String, body: String) async throws -> String {
        let r: IdResponse = try await client.request(.post("dms", body: SendDirectMessage(recipient_id: recipient.numericId, body: body)))
        return r.id
    }
    func read(userId: String) async throws {
        _ = try await client.send(.post("dms/\(userId)/read"))
    }
    func unreadCount() async throws -> Int {
        let r: UnreadDirectMessages = try await client.request(.get("dms/unread/count"))
        return r.unread
    }
}

/// Active sessions / devices (web `devices.ts`).
struct DevicesAPI: Sendable {
    let client: APIClient

    func list() async throws -> [DeviceRow] {
        try await client.request(.get("devices"))
    }
    func revoke(id: String) async throws {
        _ = try await client.send(.delete("devices/\(id)"))
    }
    /// Upsert this device/session. The backend write is non-destructive (only
    /// provided fields change), so calling with or without `pushToken` is safe —
    /// a metadata refresh never wipes a stored token, and vice-versa.
    func register(info: DeviceInfo, pushToken: String? = nil) async throws {
        _ = try await client.send(.post("devices", body: RegisterBody(
            platform: info.platform, os_version: info.osVersion, device_model: info.deviceModel,
            device_manufacturer: info.deviceManufacturer, device_id: info.deviceId,
            app_version: info.appVersion, push_token: pushToken)))
    }
    private struct RegisterBody: Encodable {
        let platform: String?; let os_version: String?; let device_model: String?
        let device_manufacturer: String?; let device_id: String?; let app_version: String?; let push_token: String?
    }
}

/// onvo Plus subscriptions (web `subscriptions.ts`).
struct SubscriptionsAPI: Sendable {
    let client: APIClient

    enum Plan: String, Sendable { case monthly = "plus_monthly", annual = "plus_annual" }

    func me() async throws -> PlusStatus {
        try await client.request(.get("subscriptions/me"))
    }
    func portal() async throws -> URL? {
        let r: LinkResponse = try await client.request(.post("subscriptions/portal"))
        return URL(string: r.url)
    }
    /// Hand a StoreKit 2 signed transaction (JWS) to the backend, which verifies
    /// it against Apple's certs, grants Plus, and links it for the notifications
    /// webhook (the ongoing source of truth).
    func apple(signedTransaction: String) async throws {
        _ = try await client.send(.post("subscriptions/apple", body: AppleBody(signed_transaction: signedTransaction)))
    }
    private struct AppleBody: Encodable { let signed_transaction: String }
}
