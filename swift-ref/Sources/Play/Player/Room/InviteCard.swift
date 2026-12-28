import SwiftUI
import OnvoPlay

/// A chosen room before entering it: what it is, how to come in, and the one button.
struct InviteCard: View {
    let ui: PlayerUI
    let invite: RoomEntryModel.Invite
    private static let refresh = Duration.seconds(8)
    @Environment(\.playerLinks) private var links

    private var entry: RoomEntryModel { ui.entry }
    private var session: PlaySession { ui.session }

    var body: some View {
        // The host can come back at any second, so the button follows the clock.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            content(entry.gate(now: context.date))
        }
        .task(id: invite.id) {
            while !Task.isCancelled {
                await entry.refreshInvite()
                try? await Task.sleep(for: Self.refresh)
            }
        }
    }

    private func content(_ gate: InviteGate) -> some View {
        @Bindable var entry = entry
        return VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            Text(tr(gate.isOwner ? "player.entry.yourRoom" : "player.entry.joinFriend"))
                .onvoFont(.title2)
                .foregroundStyle(OnvoColor.text)
                .accessibilityAddTraits(.isHeader)
            summary
            if session.hasAccount, !gate.isOwner {
                IdentityPicker(me: session.me, isAnonymous: $entry.isAnonymous)
            } else if !session.hasAccount {
                InfoNote(tr("player.entry.guest"), icon: .person, actionTitle: tr("auth.login.submit")) { links?.signIn(for: invite.id) }
            }
            if gate != .signIn, entry.asksForNickname { NicknameField(text: $entry.nickname).transition(.opacity) }
            if invite.room?.requiresCode == true, !gate.isOwner {
                CodeInput(prompt: tr("player.entry.code"), text: $entry.inviteCode)
            }
            EntryError(entry: entry)
            VStack(spacing: OnvoSpacing.md) {
                button(gate)
                // The only way back from an invitation, so it stays when nobody can play alone.
                OnvoButton(tr(session.game.needsOthers ? "common.cancel" : "player.entry.alone"), kind: .plain, fullWidth: true) {
                    entry.forgetInvite()
                    session.panel = nil
                }
            }
        }
        .onvoAnimation(OnvoMotion.control, value: entry.isAnonymous)
    }

    @ViewBuilder
    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let room = invite.room {
                Text(verbatim: room.name).onvoFont(.headline).foregroundStyle(OnvoColor.text).autoDirection(room.name)
                RoomFacts(room: room)
            } else if let failure = invite.failure {
                Text(tr("player.entry.detailsUnavailable")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                Text(failure).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                OnvoButton(tr("player.profile.retry"), icon: .refresh, kind: .secondary, size: .small) { await entry.refreshInvite() }
                    .padding(.top, 4)
            } else {
                HStack(spacing: OnvoSpacing.sm) {
                    ProgressView().controlSize(.small)
                    Text(tr("player.entry.checking")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: true)
    }

    private func button(_ gate: InviteGate) -> some View {
        OnvoButton(title(gate), size: .large, fullWidth: true) {
            if let link = entry.elsewhere { links?.open(link) } else if gate == .signIn { links?.signIn(for: invite.id) } else { entry.join() }
        }
        .disabled(!gate.isEnabled)
    }

    private func title(_ gate: InviteGate) -> String {
        switch gate {
        case .checking, .join: tr("player.entry.join")
        case .returnToRoom: tr("player.entry.return")
        case .startHosting: tr("player.entry.host")
        case .signIn: tr("player.entry.signInToPlay")
        case .hostAway(let until): "\(tr("player.host.away")) \(Countdown.text(Countdown.seconds(until: until, now: Date())))"
        case .locked: tr("player.facts.locked")
        case .full: tr("player.facts.full")
        case .request: tr("player.entry.request")
        }
    }
}

/// Access, players, seats and limits of a room in one line.
struct RoomFacts: View {
    let room: RoomListing
    var showsSeats = true

    var body: some View {
        Text(verbatim: PlayerText.access(room) + rest)
            .onvoFont(.meta)
            .foregroundStyle(OnvoColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var rest: String {
        " · " + PlayerText.line(
            tr("player.facts.playing", ["count": room.playing]),
            showsSeats ? tr("player.facts.seats", ["occupied": room.occupied, "capacity": room.capacity]) : nil,
            PlayerText.limits(room))
    }
}
