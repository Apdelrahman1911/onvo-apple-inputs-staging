import SwiftUI
import OnvoPlay

/// Everything this player may do about a seat.
struct SeatMenu: View {
    let ui: PlayerUI
    let seat: RoomMember
    let actions: SeatActions
    let name: String
    let confirm: (SeatConfirmation) -> Void
    let open: (SeatPage) -> Void

    private var session: PlaySession { ui.session }

    var body: some View {
        Section {
            if actions.profile { item("viewProfile", .person) { session.panel = .profile(seat: seat.id) } }
            if ui.canWrite(to: seat.id) {
                Button { session.panel = .message(seat: seat.id) } label: { Label(tr("player.profile.message"), onvo: .chat) }
            } else if actions.message {
                item("message", .chat) {
                    session.chat.target = .direct(seat.id)
                    session.panel = .chat
                }
            }
            if actions.silence {
                let isSilenced = session.voice.silenced.contains(seat.id)
                item(isSilenced ? "hear" : "silence", isSilenced ? .speaker : .speakerOff) { session.voice.toggleSilence(of: seat.id) }
                if !isSilenced {
                    Button { open(.volume(seat.id)) } label: {
                        Label(tr("player.member.volume", ["name": name]), onvo: .speakerLow)
                    }
                }
            }
            if actions.hideMessages {
                let isHidden = session.chat.hiddenSeats.contains(seat.id)
                Button { session.chat.setHidden(!isHidden, seat: seat.id) } label: {
                    Label(tr(isHidden ? "player.chat.showPlayer" : "player.chat.hidePlayer"), onvo: isHidden ? .eye : .eyeOff)
                }
            }
        }
        Section {
            if !actions.groups.isEmpty { groups }
            if actions.mute { item(seat.muted ? "unmute" : "mute", .ban) { mute(!seat.muted, nil) } }
            if actions.muteText { item(seat.textMuted ? "allowText" : "muteText", .chat) { mute(!seat.textMuted, .text) } }
            if actions.muteVoice { item(seat.voiceMuted ? "allowMic" : "muteMic", .micOff) { mute(!seat.voiceMuted, .voice) } }
        }
        Section {
            if actions.moderator {
                item(seat.moderator ? "removeModerator" : "makeModerator", .shield) {
                    ui.control.run("moderator/\(seat.id)", .moderator(member: seat.id, !seat.moderator, nil), haptic: .select)
                }
            }
            if actions.permissions { item("permissions", .key) { open(.permissions(seat.id)) } }
            if actions.makeHost { item("makeHost", .crown) { ask(.makeHost) } }
        }
        Section {
            if actions.kick { item("kick", .door, role: .destructive) { ask(.kick) } }
            if actions.ban { item("ban", .ban, role: .destructive) { ask(.ban) } }
        }
    }

    private var groups: some View {
        Picker(selection: Binding(get: { seat.group }, set: { group in
            ui.control.run("assign/\(seat.id)", .assign(member: seat.id, group: group), haptic: .select)
        })) {
            Text(tr("player.member.noGroup")).tag(String?.none)
            ForEach(actions.groups) { Text(verbatim: $0.label).tag(String?.some($0.id)) }
        } label: {
            Label(tr("player.member.group"), onvo: .layers)
        }
        .pickerStyle(.menu)
    }

    @ViewBuilder
    private func item(_ key: String, _ icon: OnvoIcon, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        if role == .destructive {
            DangerButton(tr("player.member.\(key)"), onvo: icon, action: action)
        } else {
            Button(role: role, action: action) { Label(tr("player.member.\(key)"), onvo: icon) }
        }
    }

    private func mute(_ value: Bool, _ medium: RoomMedium?) {
        ui.control.run("mute/\(seat.id)", .mute(member: seat.id, value, medium), haptic: .select)
    }

    private func ask(_ kind: SeatConfirmation.Kind) { confirm(SeatConfirmation(kind: kind, seat: seat.id, name: name)) }
}

/// The questions before a transfer, a kick or a ban.
struct SeatDialogs: ViewModifier {
    @Binding var confirming: SeatConfirmation?
    let ui: PlayerUI

    private var isStale: Bool { confirming.map { !$0.isAllowed(in: ui.room) } ?? false }

    func body(content: Content) -> some View {
        content.confirmationDialog(
            confirming.map { tr("player.confirm.\($0.kind.key)", ["name": $0.name]) } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible, presenting: confirming
        ) { item in
            Button(tr("player.member.\(item.kind.key)"), role: item.kind == .makeHost ? nil : .destructive) {
                ui.control.run("\(item.kind.key)/\(item.seat)", item.command, haptic: .warning)
            }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: { Text(tr("player.confirm.\($0.kind.key)Body")) }
        // The person left, or this player is not the host any more.
        .onChange(of: isStale) { if $1 { confirming = nil } }
    }
}

private extension SeatConfirmation.Kind {
    var key: String {
        switch self {
        case .makeHost: "makeHost"
        case .kick: "kick"
        case .ban: "ban"
        }
    }
}

private extension SeatConfirmation {
    var command: RoomCommand {
        switch kind {
        case .makeHost: .transfer(member: seat)
        case .kick: .kick(member: seat)
        case .ban: .ban(member: seat)
        }
    }
}

/// What a moderator may do. Every switch sends the whole list.
struct ModeratorPermissions: View {
    let ui: PlayerUI
    let seatID: String
    /// Set while a change is on its way, so that the switch does not jump back.
    @State private var expected: [RoomPermission]?
    @Environment(\.dismiss) private var dismiss

    private var seat: RoomMember? { ui.room?.member(seatID) }
    private var canEdit: Bool { ui.room?.isHost == true && seat?.moderator == true }
    private var isBusy: Bool { ui.control.isBusy("permissions/\(seatID)") }
    private var current: [RoomPermission] { expected ?? seat?.permissions ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("player.member.permissions"), subtitle: ui.session.name(of: seatID))
            PanelPage {
                GroupedSection(isRaised: true) {
                    ForEach(RoomPermission.allCases, id: \.self) { permission in
                        ToggleRow(tr(permission.titleKey), isOn: Binding(
                            get: { current.contains(permission) }, set: { set(permission, $0) }))
                    }
                }
                .disabled(isBusy)
            }
            .commandError(ui.control)
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
        .onChange(of: isBusy) { if !$1 { expected = nil } }
        // The person left, lost the role, or this player is not the host any more.
        .onChange(of: canEdit) { if !$1 { dismiss() } }
    }

    private func set(_ permission: RoomPermission, _ isOn: Bool) {
        let next = RoomPermission.allCases.filter { $0 == permission ? isOn : current.contains($0) }
        expected = next
        ui.control.run("permissions/\(seatID)", .moderator(member: seatID, true, next))
    }
}

private extension RoomPermission {
    var titleKey: String {
        switch self {
        case .admit: "player.room.requests"
        case .lock: "player.room.lock"
        case .mute: "player.member.mute"
        case .kick: "player.member.kick"
        case .ban: "player.member.ban"
        case .assign: "player.member.assign"
        }
    }
}
