import SwiftUI
import OnvoPlay

/// Create a room, join one, or go on alone. The game keeps running behind it.
struct RoomEntryView: View {
    let ui: PlayerUI
    @Environment(\.playerLinks) private var links

    private var session: PlaySession { ui.session }
    private var entry: RoomEntryModel { ui.entry }

    var body: some View {
        if let invite = entry.invite {
            InviteCard(ui: ui, invite: invite)
        } else {
            create
            PublicRooms(entry: entry)
        }
    }

    @ViewBuilder
    private var create: some View {
        @Bindable var entry = entry
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            Text(tr("player.entry.together"))
                .onvoFont(.title2)
                .foregroundStyle(OnvoColor.text)
                .accessibilityAddTraits(.isHeader)
            if session.hasAccount {
                IdentityPicker(me: session.me, isAnonymous: $entry.isAnonymous)
                if entry.isAnonymous { NicknameField(text: $entry.nickname).transition(.opacity) }
                RoomSetupForm(entry: entry)
                if session.game.player.roomStart == .solo, session.hasSoloSave {
                    Hint(tr("player.entry.soloSave"), icon: .save)
                }
            } else {
                EntryError(entry: entry)
                OnvoButton(tr("player.entry.signInToCreate"), size: .large, fullWidth: true) { links?.signIn() }
            }
        }
        .onvoAnimation(OnvoMotion.control, value: entry.isAnonymous)
    }
}

/// The way into a new room. It stays in sight at the bottom of the sheet, because the form
/// is longer than the sheet and most people change nothing in it.
struct CreateRoomBar: View {
    let entry: RoomEntryModel
    /// Goes on without a room. Only where the page came up by itself, and the game can be played alone.
    var onAlone: (() -> Void)?

    var body: some View {
        VStack(spacing: OnvoSpacing.sm) {
            EntryError(entry: entry).background(OnvoColor.sheet, in: RoundedRectangle.onvo(OnvoRadius.xl))
            OnvoButton(tr("player.entry.create"), icon: .plus, size: .large, fullWidth: true) { entry.create() }
            if let onAlone { OnvoButton(tr("player.entry.alone"), kind: .plain, fullWidth: true, action: onAlone) }
        }
        .onvoAnimation(OnvoMotion.control, value: entry.error)
    }
}

/// Why the last try failed, with a way to sign in when that helps.
struct EntryError: View {
    let entry: RoomEntryModel
    @Environment(\.playerLinks) private var links

    var body: some View {
        if let error = entry.error {
            InfoNote(error, icon: .alert, tone: .danger,
                     actionTitle: entry.needsSignIn ? tr("auth.login.submit") : nil) { links?.signIn() }
                .transition(.opacity)
        }
    }
}

/// A name for this one room. It may stay empty.
struct NicknameField: View {
    @Binding var text: String
    var error: String?

    var body: some View {
        OnvoTextField(tr("player.entry.guestName"), text: $text, prompt: tr("player.entry.guestNamePrompt"), error: error,
                      limit: RoomNickname.maxLength)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
    }
}

/// Shows up under the own name, or without a profile and flag.
struct IdentityPicker: View {
    let me: RoomPerson?
    @Binding var isAnonymous: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Text(tr("player.entry.playAs"))
                .onvoFont(.meta, weight: .semibold)
                .foregroundStyle(OnvoColor.text)
            AdaptiveRow {
                ChoiceTile(isOn: !isAnonymous) { isAnonymous = false } label: { ownProfile }
                ChoiceTile(isOn: isAnonymous) { isAnonymous = true } label: { mask }
            }
            .fixedSize(horizontal: false, vertical: true)
            if isAnonymous { Hint(tr("player.entry.privateHint")).transition(.opacity) }
        }
        .onvoAnimation(OnvoMotion.control, value: isAnonymous)
        .sensoryFeedback(.selection, trigger: isAnonymous)
    }

    private var ownProfile: some View {
        HStack(spacing: 9) {
            Avatar(url: me?.avatarUrl, name: me?.name ?? "", size: 32)
            VStack(alignment: .leading, spacing: 1) {
                MemberName(me?.name ?? tr("player.entry.myProfile"), badges: me?.badgeMarks ?? [], style: .label)
                if let me {
                    Text(verbatim: "\u{2066}@\(me.username)\u{2069}")
                        .onvoFont(.caption)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var mask: some View {
        HStack(spacing: 9) {
            GuestAvatar(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("player.entry.anonymous")).onvoFont(.label).lineLimit(1, large: 3)
                Text(tr("player.entry.hideProfile")).onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary).lineLimit(2, large: 4)
            }
        }
    }
}
