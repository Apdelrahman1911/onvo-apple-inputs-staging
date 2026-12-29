import Foundation

/// One report from creator/analytics/engagement. An all-games report is calculated by
/// the service so a player who played two games still counts once for the creator.
struct CreatorEngagement: Decodable, Sendable, Equatable {
    let asOf, sessions, withTime, activeP50Seconds, activeP90Seconds, activeSeconds, meaningful: Int
    let peakMinutePlayers, peakMinuteAt, members, memberSeconds, players, replayers, dau, wau, mau: Int
    let mature7, back7, mature30, back30, attempted, ready, failed, cancelled, unresolved: Int
    let timed, readyP50Ms, readyP95Ms, within2s, within5s, within10s: Int
    let web, ios, android, desktop, network, archive, runtime, timeout: Int
    let exposures, opened, converted: Int
    let hourly: [Hour]

    // A missing breakdown is disabled or unsupported. An empty array means
    // the report ran and no rows qualified. Neither means zero players.
    let countries: [Country]?
    let regions: [Region]?
    let devices: [Device]?
    let rooms: Rooms?
    let storage: Storage?
    let invites: [Invite]?
    let performance: Performance?
    let milestones: [Milestone]?
    let releases: [Release]?

    struct Hour: Decodable, Sendable, Equatable, Identifiable {
        let at, players, attempts, errors: Int
        var id: Int { at }
    }

    /// Launch failures can be the only activity. They still belong in the panel.
    var hasActivity: Bool {
        sessions > 0 || attempted > 0 || exposures > 0 || players > 0 || mau > 0 ||
            hourly.contains { $0.attempts > 0 || $0.errors > 0 || $0.players > 0 } ||
            (rooms?.joins ?? 0) > 0 || (invites?.contains { $0.sent > 0 } == true)
    }

    static let minimumAudience = 20

    struct Country: Decodable, Sendable, Equatable, Identifiable {
        let country: String
        let players, starts, returning, seconds, withTime: Int
        var id: String { country }
        var visible: Bool {
            OnvoCountry.byCode[country] != nil && players >= minimumAudience && starts >= players &&
                (0...players).contains(returning) && (0...starts).contains(withTime) && seconds >= withTime &&
                (withTime > 0 || seconds == 0)
        }
    }

    struct Region: Decodable, Sendable, Equatable, Identifiable {
        let area: String
        let players: Int
        var id: String { area }
        var visible: Bool {
            ["002", "019", "142", "150", "009"].contains(area) && players >= minimumAudience
        }
    }

    struct Device: Decodable, Sendable, Equatable, Identifiable {
        let family, name: String
        let starts: Int
        var id: String { family + "/" + name }
    }

    struct Rooms: Decodable, Sendable, Equatable {
        let created, switches, closed, joins, spectators, leaves, reconnects: Int
        let secondPlayer, secondPlayerMs, approvalWaits, approvalWaitMs, recovered, recoveryMs, playerSeconds: Int
    }

    struct Storage: Decodable, Sendable, Equatable {
        let read, wrote, both: Int
    }

    struct Invite: Decodable, Sendable, Equatable, Identifiable {
        let channel: String
        let sent, interested, joined: Int
        var id: String { channel }
    }

    struct Performance: Decodable, Sendable, Equatable {
        let samples, downloadMs, verifyMs, mountMs, archiveBytes, frameSamples, slowFrames, taskSamples, slowTasks: Int
    }

    struct Milestone: Decodable, Sendable, Equatable, Identifiable {
        let slot, started, completed, failed, objectives, tutorials: Int
        var id: Int { slot }
    }

    struct Release: Decodable, Sendable, Equatable, Identifiable {
        let version, guests, free, plus, creators: Int
        var id: Int { version }
    }
}
