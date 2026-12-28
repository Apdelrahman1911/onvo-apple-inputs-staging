import Foundation
import OnvoPlay

/// Words of the player that need more than a key.
@MainActor
enum PlayerText {
    static func error(_ error: Error, inRoom: Bool = false) -> String {
        tr(PlayerWords.error((error as? PlayError)?.code ?? "unknown", inRoom: inRoom))
    }

    static func title(of game: Game) -> String { game.manifest.text(in: L.shared.locale.rawValue).title }

    /// "3 / 8", in this order in both writing directions.
    static func fraction(_ used: Int, _ total: Int) -> String { "\u{2066}\(used) / \(total)\u{2069}" }

    /// Texts next to each other, without the empty ones.
    static func line(_ parts: String?...) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Time

    private static var locale: Locale { L.shared.locale.format() }

    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale))
    }

    static func timeAndDay(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale).month(.abbreviated).day().hour().minute())
    }

    /// "42 seconds left", for VoiceOver.
    static func timeLeft(_ seconds: Int) -> String {
        let words = Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide).locale(locale))
        return tr("player.a11y.timeLeft", ["time": words])
    }

    // MARK: Countries

    static func country(_ code: String?) -> OnvoCountry? {
        code.flatMap { code in OnvoCountry.all.first { $0.id == code.uppercased() } }
    }

    static func countryName(_ country: OnvoCountry) -> String {
        country.name()
    }

    private static func names(_ codes: [String]) -> String {
        let shown = codes.prefix(3).map { code in country(code).map(countryName) ?? code }
            .formatted(.list(type: .and, width: .narrow).locale(locale))
        return codes.count > 3 ? "\(shown) \(OnvoFormat.leftToRight("+\(codes.count - 3)"))" : shown
    }

    // MARK: Rooms

    static func activity(_ activity: RoomActivity) -> String {
        tr("player.activity", count: activity.rooms, ["playing": activity.playing, "rooms": activity.rooms])
    }

    static func limit(_ limit: RoomLimit) -> String {
        switch limit {
        case .countries(let codes): "\(tr("player.facts.countries")): \(names(codes))"
        case .locked: tr("player.facts.locked")
        case .full: tr("player.facts.full")
        case .code: tr("player.facts.code")
        case .approval: tr("player.facts.approval")
        }
    }

    static func access(_ room: RoomListing) -> String {
        tr(room.listed ? "player.facts.public" : "player.facts.private")
    }

    static func limits(_ room: RoomListing) -> String {
        RoomLimit.all(of: room).map(limit).joined(separator: " · ")
    }

    static func plan(_ policy: RoomPolicy) -> String {
        line(tr(policy.tier == "free" ? "player.plan.free" : "player.plan.plus"),
             policy.expiresAt.map { tr("player.plan.ends", ["time": timeAndDay(Date(timeIntervalSince1970: $0 / 1000))]) }
                ?? tr("player.plan.noLimit"),
             policy.voiceIncluded ? nil : tr("player.plan.voiceOff"))
    }

    static func plan(_ benefits: RoomBenefits) -> String {
        line(tr(benefits.tier == "free" ? "player.plan.free" : "player.plan.plus"),
             benefits.lifetimeSeconds.map { tr("player.plan.minutes", ["minutes": Int(($0 / 60).rounded(.up))]) }
                ?? tr("player.plan.noLimit"),
             tr("player.plan.hosted", count: benefits.hostedRooms),
             tr("player.plan.sessions", count: benefits.playSessions),
             benefits.voiceIncluded ? tr("player.plan.voice", ["kbps": benefits.audioBitrate / 1000]) : tr("player.plan.voiceNeedsPlus"),
             benefits.prioritySeconds > 0 ? tr("player.plan.priority") : nil)
    }

    /// The one sentence about who can come in.
    static func accessNote(_ room: RoomListing) -> String {
        if room.locked { return tr("player.room.noteLocked") }
        if room.requiresCode { return tr("player.room.noteCode") }
        return tr(room.listed ? "player.room.notePublic" : "player.room.notePrivate")
    }

    // MARK: Seats

    static func standing(_ standing: SeatStanding) -> String {
        switch standing {
        case .reconnecting: tr("player.member.reconnecting")
        case .host: tr("player.member.owner")
        case .moderator: tr("player.member.moderator")
        case .spectator: tr("player.member.spectator")
        case .player: tr("player.member.role")
        }
    }

    /// Everything about a seat below its name.
    static func seat(_ seat: RoomMember, in room: RoomSnapshot) -> String {
        let home = country(seat.country)
        return line(home.map(countryName),
                    standing(SeatStanding(seat, hostID: room.hostID)),
                    seat.group.flatMap { id in room.channels.groups.first { $0.id == id }?.label },
                    seat.role.map { tr("player.member.gameRole", ["role": $0]) },
                    muted(seat))
    }

    private static func muted(_ seat: RoomMember) -> String? {
        if seat.textMuted, seat.voiceMuted { return tr("player.member.muted") }
        if seat.textMuted { return tr("player.member.textMuted") }
        return seat.voiceMuted ? tr("player.member.micMuted") : nil
    }

    static func seatVoice(_ voice: SeatVoice) -> String {
        switch voice {
        case .silenced: tr("player.voice.silenced")
        case .speaking: tr("player.voice.speaking")
        case .micOn: tr("player.voice.micOn")
        case .listening: tr("player.voice.listening")
        }
    }

    /// A person at the door has no seat yet, so there is only a nickname or the code to go by.
    static func name(of request: RoomJoinRequest) -> String {
        if request.guest || request.anonymous == true, let name = request.guestName, !name.isEmpty { return name }
        let code = String(request.member.suffix(4)).uppercased()
        let kind = request.anonymous == true ? "anonymous" : request.guest ? "guest" : "player"
        return tr("player.member.\(kind)", ["code": code])
    }

    // MARK: Chat

    static func conversation(_ target: RoomChatTarget, in room: RoomSnapshot, name: (String) -> String) -> String {
        switch target {
        case .room: tr("player.chat.targetRoom")
        case .group: tr("player.chat.targetGroup", ["group": room.audience.group?.label ?? ""])
        case .direct(let seat): tr("player.chat.targetPrivate", ["name": name(seat)])
        }
    }

    static func placeholder(_ availability: RoomChatModel.Availability, target: RoomChatTarget) -> String {
        switch (availability, target) {
        case (.ready, .room): tr("player.chat.messageRoom")
        case (.ready, .group): tr("player.chat.messageGroup")
        case (.ready, .direct): tr("player.chat.messagePrivate")
        case (.muted, _): tr("player.chat.muted")
        case (.reconnecting, _): tr("player.presence.reconnecting")
        case (.readOnly, _): tr("player.chat.readOnly")
        case (.off, _): tr("player.chat.off")
        }
    }
}

extension RoomPerson {
    var name: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return "@" + username
    }

    var badgeMarks: [BadgeMark] { author.badgeMarks }

    /// The same person for the parts of the app that know accounts.
    var author: Author {
        Author(id: id, username: username, displayName: displayName, avatarUrl: avatarUrl, isVerified: isVerified,
               membershipBadge: membershipBadge, creatorBadge: creatorBadge, badges: badges ?? [],
               isBusiness: accountType == "business", affiliation: affiliation.map { Affiliation(id: $0.id, username: $0.username, displayName: $0.displayName, avatarUrl: $0.avatarUrl) })
    }
}
