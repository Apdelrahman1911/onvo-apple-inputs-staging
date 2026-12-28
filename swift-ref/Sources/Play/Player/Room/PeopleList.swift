import SwiftUI
import OnvoPlay

/// Everybody in the room, in the order they came.
struct PeopleList: View {
    let ui: PlayerUI
    let room: RoomSnapshot
    @State private var confirming: SeatConfirmation?
    @State private var page: SeatPage?

    var body: some View {
        GroupedSection(tr("player.room.people"), isRaised: true) {
            ForEach(room.members) { seat in
                SeatRow(ui: ui, room: room, seat: seat,
                          actions: SeatActions(seat: seat, in: room, hasProfile: ui.session.people[seat.id] != nil,
                                               isBlocked: ui.session.chat.blockedSeats.contains(seat.id)),
                          confirm: { confirming = $0 }, open: { page = $0 })
                    .transition(.opacity)
            }
        }
        .onvoAnimation(OnvoMotion.control, value: room.members.map(\.id))
        .modifier(SeatDialogs(confirming: $confirming, ui: ui))
        .seatPage($page, ui: ui)
    }
}

private struct SeatRow: View {
    let ui: PlayerUI
    let room: RoomSnapshot
    let seat: RoomMember
    let actions: SeatActions
    let confirm: (SeatConfirmation) -> Void
    let open: (SeatPage) -> Void

    private var session: PlaySession { ui.session }
    private var person: RoomPerson? { session.people[seat.id] }
    private var name: String { session.name(of: seat.id) }

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            Button {
                if actions.profile { session.panel = .profile(seat: seat.id) }
            } label: {
                HStack(spacing: OnvoSpacing.md) {
                    SeatFace(seat: seat, person: person, name: name, size: 44)
                        .background { SpeakingRing(voice: session.voice, seat: seat.id) }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            MemberName(name, badges: person?.badgeMarks ?? [], style: .callout, weight: .semibold)
                            if seat.id == room.selfID {
                                Text(verbatim: "· \(tr("player.member.you"))").onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                                    // A long name gives way, not this.
                                    .fixedSize()
                                    .layoutPriority(1)
                            }
                        }
                        .foregroundStyle(OnvoColor.text)
                        Text(verbatim: PlayerText.seat(seat, in: room))
                            .onvoFont(.label, weight: .regular)
                            .foregroundStyle(OnvoColor.textSecondary)
                            .lineLimit(2)
                        SeatVoiceLine(ui: ui, seat: seat.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            // A person without a profile is not a button.
            .accessibilityRemoveTraits(actions.profile ? [] : .isButton)
            .accessibilityElement(children: .combine)
            if !actions.isEmpty {
                Menu { menu } label: {
                    Icon(.more, size: 20)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(tr("player.member.manage", ["name": name]))
            }
        }
        .opacity(seat.connected ? 1 : 0.55)
        .padding(.leading, OnvoSpacing.lg)
        .padding(.trailing, OnvoSpacing.xs)
        .padding(.vertical, 6)
        .contextMenu { if !actions.isEmpty { menu } }
    }

    private var menu: some View {
        SeatMenu(ui: ui, seat: seat, actions: actions, name: name, confirm: confirm, open: open)
    }
}

/// Photo, flag of a guest, or the picture of somebody who hides.
struct SeatFace: View {
    let seat: RoomMember?
    let person: RoomPerson?
    let name: String
    let size: CGFloat

    var body: some View {
        if person == nil, seat?.guest == true, seat?.anonymous != true {
            Group {
                if let country = PlayerText.country(seat?.country) {
                    CountryFlag(country, size: size * 0.5)
                } else {
                    Icon(.globe, size: size * 0.5).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .frame(width: size, height: size)
            .background(OnvoColor.fill, in: Circle())
            .accessibilityHidden(true)
        } else if seat?.anonymous == true {
            GuestAvatar(size: size)
        } else {
            Avatar(url: person?.avatarUrl, name: name, size: size)
        }
    }
}

/// Views of their own, because voices change much more often than people.
struct SpeakingRing: View {
    let voice: VoiceModel
    let seat: String

    var body: some View {
        let isSpeaking = voice.speaking.contains(seat) && !voice.silenced.contains(seat)
        VoiceAura(source: .talking(isSpeaking), reach: 0.5, hasRim: true).accessibilityHidden(true)
    }
}

private struct SeatVoiceLine: View {
    let ui: PlayerUI
    let seat: String

    var body: some View {
        let voice = ui.session.voice
        if let state = SeatVoice(seat: seat, isConnected: voice.link == .connected || voice.link == .rotating,
                                 silenced: voice.silenced, speaking: voice.speaking, openMics: voice.openMics) {
            Text(PlayerText.seatVoice(state))
                .onvoFont(.caption)
                .foregroundStyle(state == .speaking ? OnvoColor.accent : OnvoColor.textTertiary)
        }
    }
}
