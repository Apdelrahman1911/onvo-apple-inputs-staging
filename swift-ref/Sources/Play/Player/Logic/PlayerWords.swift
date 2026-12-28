import Foundation
import OnvoPlay

/// Which text belongs to a state. Only keys, so the choice can be tested without the app.
enum PlayerWords {
    /// Codes with a text of their own in `player.error.*`.
    static let errorCodes: Set<String> = [
        "account_required", "room_limit", "session_limit", "queue_active", "queue_full", "connection_capacity",
        "room_expired", "group_changed", "game_managed", "invalid_channels", "unknown_group", "declined",
        "request_expired", "access_changed", "ended", "already_joined", "connection_lost", "unauthorized", "conflict",
        "bad_code", "full", "country_restricted", "invalid_countries", "host_away", "locked", "unavailable",
        "invalid_room", "try_later", "chat_disabled", "protected_member", "ban_limit", "mute_limit", "kick_limit",
        "host_only", "worker_unavailable", "voice_disabled", "voice_plus_required", "rate_limited", "invalid_grant",
        "ineligible", "unknown_member", "spectator", "reservation_lost", "timeout", "lab_full", "suspended",
        "voice_unavailable", "validation_failed", "service_unavailable", "invalid_guest_name",
        "game_changed", "game_reconnect_required", "game_guests", "game_capacity",
    ]

    private static let otherNames = [
        "checkpoint_unavailable": "worker_unavailable",
        "rules_unavailable": "worker_unavailable",
        "expired": "connection_lost",
        "reconnect_failed": "connection_lost",
        // The device itself has no connection. In a room "offline" means the socket is coming back.
        "offline": "offline_device",
    ]

    /// - Parameter inRoom: commands to a room that is reconnecting are refused with `offline` too.
    static func error(_ code: String, inRoom: Bool = false) -> String {
        if code == "offline", inRoom { return "player.error.offline" }
        if code == "content_rules" { return "ui.failure.rules.short" }
        if let other = otherNames[code] { return "player.error." + other }
        return "player.error." + (errorCodes.contains(code) ? code : "unknown")
    }

    /// Refusals that mean "this account", so signing in is the way on.
    static func needsSignIn(_ code: String) -> Bool { code == "unauthorized" || code == "account_required" }

    static func ending(_ reason: String) -> String {
        let known: Set<String> = ["host_timeout", "room_expired", "kicked", "banned", "replaced", "reconnect_failed"]
        return "player.closed." + (known.contains(reason) ? reason : "other")
    }

    /// The seat was lost, but the room may still be there.
    static func canRejoin(after reason: String) -> Bool {
        ["reconnect_failed", "reservation_lost", "expired", "connection_lost"].contains(reason)
    }

    /// The room is gone for everybody, and not only for this player.
    static func isRoomOver(_ reason: String) -> Bool {
        !canRejoin(after: reason) && !["kicked", "banned", "replaced"].contains(reason)
    }

    static func failure(_ failure: PlayFailure) -> String {
        switch failure {
        case .offline: "player.load.offlineMissing"
        case .missing: "player.load.missing"
        case .region: "player.load.region"
        case .signIn: "player.load.signIn"
        case .storageFull: "player.load.storageFull"
        case .startFailed: "player.load.failed"
        case .stopped: "player.load.stopped"
        case .service: "player.load.service"
        case .leftBehind: "player.load.leftBehind"
        }
    }

    static func voiceIssue(_ issue: VoiceIssue) -> String {
        switch issue {
        case .access: "player.voice.failedAccess"
        case .signal: "player.voice.failedSignal"
        case .media: "player.voice.failedMedia"
        case .ended: "player.voice.failedSession"
        case .offline: "player.voice.failedOffline"
        case .microphoneDenied: "player.voice.blocked"
        case .microphoneMissing: "player.voice.noMic"
        case .microphoneBusy: "player.voice.micBusy"
        case .microphoneInterrupted: "player.voice.micInterrupted"
        case .microphoneFailed: "player.voice.micFailed"
        case .sendFailed: "player.voice.sendFailed"
        case .listenOnly: "player.voice.onlyListen"
        }
    }
}

/// The way on from a game that is not running. Every failure can also be closed.
enum FailureAction: Equatable {
    case reload, retry, signIn
    /// Asks the room again, from its own page.
    case room

    init?(_ failure: PlayFailure) {
        switch failure {
        case .startFailed, .stopped, .service: self = .reload
        case .offline, .storageFull: self = .retry
        case .signIn: self = .signIn
        case .leftBehind: self = .room
        case .missing, .region: return nil
        }
    }
}

/// Time left, always written left to right with Latin digits.
enum Countdown {
    static func seconds(until deadline: Date, now: Date) -> Int {
        max(0, Int(deadline.timeIntervalSince(now).rounded(.up)))
    }

    /// `m:ss`
    static func text(_ seconds: Int) -> String {
        "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
    }

    /// Spoken only now and then, not every second.
    static func isSpoken(_ seconds: Int) -> Bool { [60, 30, 10].contains(seconds) }
}

/// The one line under the controls. The most urgent one wins.
enum PlayerBanner: Equatable {
    case release(ReleaseNotice)
    case ownRoom(HostReturn)
    case hostAway(HostReturn)
    case ending(RoomEnding)
    case waiting(RoomEntryState)
    case notice(PlayNotice)

    init?(release: ReleaseNotice?, hostReturn: HostReturn?, ending: RoomEnding?, entry: RoomEntryState, notice: PlayNotice?) {
        if let release { self = .release(release) }
        // It leads somewhere and stays only for seconds, the others are still there after it.
        else if let notice, notice.action != nil { self = .notice(notice) }
        else if let hostReturn { self = hostReturn.isMine ? .ownRoom(hostReturn) : .hostAway(hostReturn) }
        else if let ending { self = .ending(ending) }
        else if entry.isBusy { self = .waiting(entry) }
        else if let notice { self = .notice(notice) }
        else { return nil }
    }
}
