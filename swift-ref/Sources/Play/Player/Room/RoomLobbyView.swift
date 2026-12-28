import SwiftUI
import OnvoPlay

/// The room from the inside: who is here, who wants in, and what this player may change.
struct RoomLobbyView: View {
    let ui: PlayerUI
    let room: RoomSnapshot

    private var control: RoomControlModel { ui.control }

    var body: some View {
        card
        if room.canSwitchGame { SwitchGameRow(ui: ui) }
        if !room.requests.isEmpty { JoinRequests(room: room, control: control) }
        VoiceBox(ui: ui, room: room)
        PeopleList(ui: ui, room: room)
        if room.isHost { RoomControls(room: room, control: control, entry: ui.entry) }
        RoomExit(ui: ui, room: room)
    }

    private var isLocked: Bool { room.listing.locked }

    /// What the room is, its seats, and the way to fill them.
    private var card: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            header
            SeatCircles(people: ui.session.faces, occupied: room.listing.occupied, capacity: room.listing.capacity, isLocked: isLocked,
                        open: show, invite: invite)
            access
        }
        .padding(OnvoSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(isRaised: true)
        .onvoAnimation(value: isLocked)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: room.listing.name)
                    .onvoFont(.title2)
                    .foregroundStyle(OnvoColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: OnvoSpacing.sm)
                Text(verbatim: PlayerText.fraction(room.listing.occupied, room.listing.capacity))
                    .onvoFont(.headline)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.text)
                    .contentTransition(.numericText())
                    .accessibilityLabel(tr("player.facts.seats", ["occupied": room.listing.occupied, "capacity": room.listing.capacity]))
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Icon(isLocked ? .lock : room.listing.listed ? .globe : .link, filled: isLocked, size: 15)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                    .accessibilityHidden(true)
                if isLocked { Text(tr("player.facts.locked")).onvoFont(.meta, weight: .semibold) } else { RoomFacts(room: room.listing, showsSeats: false) }
            }
            .foregroundStyle(isLocked ? OnvoColor.danger : OnvoColor.textSecondary)
            if let policy = room.policy { RoomPlanLine(policy: policy) }
        }
    }

    private var access: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            AdaptiveRow {
                OnvoButton(tr("invite.title.room"), icon: .personPlus, fullWidth: true, action: invite)
                    .disabled(isLocked)
                if room.can(.lock) {
                    // Red while the door is shut, so nobody wonders why no friend can come in.
                    OnvoButton(tr(isLocked ? "player.room.unlock" : "player.room.lock"), icon: isLocked ? .unlock : .lock,
                               kind: isLocked ? .destructive : .secondary, fullWidth: true, isLoading: control.isBusy("lock")) {
                        control.run("lock", .lock(!isLocked), haptic: .thud)
                    }
                }
            }
            Hint(PlayerText.accessNote(room.listing))
            // Everybody should know why they are in another group all of a sudden.
            if room.audience.managed {
                Hint(tr("player.channels.managed", ["group": room.audience.group?.label ?? tr("player.channels.room")]), icon: .layers)
            }
        }
    }

    private func invite() { ui.inviteFromRoom() }

    private func show(_ person: RoomFace) {
        guard let seat = ui.session.people.first(where: { $0.value.username.caseInsensitiveCompare(person.username) == .orderedSame })?.key else { return }
        ui.session.panel = .profile(seat: seat)
    }
}

/// Plan and end of the room. The last minutes count down.
private struct RoomPlanLine: View {
    let policy: RoomPolicy

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            if let end = policy.expiresAt.map({ Date(timeIntervalSince1970: $0 / 1000) }),
               end.timeIntervalSince(context.date) <= policy.warningSeconds {
                HStack(spacing: 6) {
                    Icon(.timer, size: 16).accessibilityHidden(true)
                    Text(tr("player.toast.endsSoon", ["time": PlayerText.time(end)]))
                    CountdownText(deadline: end)
                }
                .onvoFont(.meta, weight: .semibold)
                .foregroundStyle(OnvoColor.warning)
            } else {
                Text(verbatim: PlayerText.plan(policy)).onvoFont(.meta).foregroundStyle(OnvoColor.textTertiary)
            }
        }
    }
}

/// A switch that moves at once and goes back when the room refuses.
struct RoomSwitch: View {
    let title: String
    let icon: OnvoIcon?
    let item: RoomControlModel.Switch
    let value: Bool
    let control: RoomControlModel

    init(_ title: String, icon: OnvoIcon? = nil, item: RoomControlModel.Switch, value: Bool, control: RoomControlModel) {
        self.title = title
        self.icon = icon
        self.item = item
        self.value = value
        self.control = control
    }

    var body: some View {
        ToggleRow(title, icon: icon, isOn: Binding(get: { control.value(item, value) }, set: { control.set(item, to: $0) }))
    }
}

/// People at the door. Host and moderators decide.
private struct JoinRequests: View {
    let room: RoomSnapshot
    let control: RoomControlModel

    var body: some View {
        GroupedSection(tr("player.room.requests"), isRaised: true) {
            ForEach(room.requests) { request in
                row(request).transition(.opacity)
            }
        }
        .onvoAnimation(OnvoMotion.control, value: room.requests)
    }

    private func row(_ request: RoomJoinRequest) -> some View {
        let name = PlayerText.name(of: request)
        let isBusy = control.isBusy("request/\(request.id)")
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: OnvoSpacing.sm) { label(request, name: name); Spacer(minLength: 0); buttons(request, name: name) }
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) { label(request, name: name); buttons(request, name: name) }
        }
        .disabled(isBusy)
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, OnvoSpacing.sm)
    }

    private func label(_ request: RoomJoinRequest, name: String) -> some View {
        HStack(spacing: 7) {
            CountryFlag(code: request.country)
            Text(verbatim: PlayerText.line(name, request.spectator ? tr("player.member.spectator") : nil))
                .onvoFont(.callout)
                .foregroundStyle(OnvoColor.text)
                .lineLimit(1, large: 3)
        }
    }

    private func buttons(_ request: RoomJoinRequest, name: String) -> some View {
        HStack(spacing: OnvoSpacing.sm) {
            button("player.room.decline", kind: .secondary, request, name: name, approve: false)
            button("player.room.approve", kind: .primary, request, name: name, approve: true)
        }
        .fixedSize()
    }

    private func button(_ key: String, kind: OnvoButtonStyle.Kind, _ request: RoomJoinRequest, name: String, approve: Bool) -> some View {
        OnvoButton(tr(key), kind: kind, size: .small) {
            control.run("request/\(request.id)", .decide(request: request.id, approve: approve), haptic: .select)
        }
        .accessibilityLabel("\(tr(key)) · \(name)")
    }
}

/// Leaving, ending and reporting.
private struct RoomExit: View {
    let ui: PlayerUI
    let room: RoomSnapshot
    @State private var asksToEnd = false
    @State private var report: PlayerReport?

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            if room.isHost, room.connectedPlayers > 1 {
                InfoNote(tr("player.room.hostNote"), icon: .crown)
            }
            OnvoButton(tr("player.room.leave"), icon: .door, kind: .secondary, size: .large, fullWidth: true) {
                Haptics.play(.thud)
                ui.session.leaveRoom()
            }
            if room.isHost {
                OnvoButton(tr("player.room.end"), kind: .destructive, size: .large, fullWidth: true,
                           isLoading: ui.control.isBusy("end")) { asksToEnd = true }
            } else if room.listing.listed, !ui.game.isLink {
                OnvoButton(tr("player.room.report"), icon: .flag, kind: .plain) { report = .room(id: room.id, game: ui.game.id) }
            }
        }
        .confirmationDialog(tr("player.room.endAsk"), isPresented: $asksToEnd, titleVisibility: .visible) {
            Button(tr("player.room.end"), role: .destructive) { ui.control.run("end", .end, haptic: .warning) }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(tr("player.room.endBody"))
        }
        .onChange(of: room.isHost) { if !$1 { asksToEnd = false } }
        .playerReport($report, session: ui.session)
    }
}
