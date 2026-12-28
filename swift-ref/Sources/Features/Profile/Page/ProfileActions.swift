import SwiftUI

/// The buttons of the own profile.
struct OwnProfileActions: View {
    let onEdit: () -> Void
    let onShare: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ActionLine {
            OnvoButton(tr("profile.editShort"), icon: textSize.isAccessibilitySize ? nil : .pencil, kind: .onGlow,
                       fullWidth: true, action: onEdit)
            OnvoButton(tr("profile.share"), icon: textSize.isAccessibilitySize ? nil : .share, kind: .onGlow,
                       fullWidth: true, action: onShare)
        }
    }
}

/// The buttons on somebody else's profile.
struct ProfileActions: View {
    let profile: Profile
    let onAsk: () -> Void
    let onFollowed: () -> Void
    let onGone: () -> Void

    @Environment(AppRouter.self) private var router
    @Environment(AppModel.self) private var app
    private var people = PeopleActions()

    init(profile: Profile, onAsk: @escaping () -> Void, onFollowed: @escaping () -> Void, onGone: @escaping () -> Void) {
        self.profile = profile
        self.onAsk = onAsk
        self.onFollowed = onFollowed
        self.onGone = onGone
    }

    /// One of the two stands out: Follow first, and once that is done, Message.
    private var isFollowing: Bool { people.state(profile.author) == .following }

    var body: some View {
        ActionLine {
            FollowControl(profile.author, style: .profile, onFollow: onFollowed, onGone: onGone)
                .accessibilityHint(app.isMember ? "" : tr("profile.follow.signIn", ["username": profile.username]))
            if profile.access != .blocked { message }
            GiftButton(person: profile.author)
        }
    }

    /// The one way to write to somebody: a chat between two, or a message that hides its sender.
    private var message: some View {
        Menu {
            Button {
                router.asMember(.messages) {
                    router.open(.direct(ChatPeer(handle: profile.username, author: profile.author)))
                }
            } label: {
                choice(tr("profile.message.direct"),
                       app.isMember ? tr("profile.message.named") : tr("profile.message.signIn", ["username": profile.username]), .chat)
            }
            Button(action: onAsk) { choice(tr("ask.box.anonymous"), tr("ask.hidden"), .incognito) }
        } label: {
            OnvoButtonLabel(tr("dm.message"), icon: .inbox, isFilled: false)
        }
        .menuStyle(.button)
        .buttonStyle(.onvo(isFollowing ? .inverse : .onGlow, fullWidth: true))
        .menuOrder(.fixed)
    }

    /// The menu shows the second line only when nothing is around the three.
    @ViewBuilder
    private func choice(_ title: String, _ explanation: String, _ icon: OnvoIcon) -> some View {
        Text(title)
        Text(explanation)
        Image(onvo: icon)
    }
}

/// Everything else about somebody's profile, in the toolbar opposite the way back.
struct ProfileMenu: View {
    let profile: Profile
    let suggested: SuggestedPeople?
    let hasStory: Bool
    let onShare: () -> Void
    let onSuggested: () -> Void
    let onAvatar: () -> Void
    let onBlock: () -> Void

    @Environment(AppRouter.self) private var router
    @Environment(AppModel.self) private var app
    private var people = PeopleActions()

    init(profile: Profile, suggested: SuggestedPeople?, hasStory: Bool,
         onShare: @escaping () -> Void, onSuggested: @escaping () -> Void, onAvatar: @escaping () -> Void,
         onBlock: @escaping () -> Void) {
        self.profile = profile
        self.suggested = suggested
        self.hasStory = hasStory
        self.onShare = onShare
        self.onSuggested = onSuggested
        self.onAvatar = onAvatar
        self.onBlock = onBlock
    }

    private var isBlocked: Bool { profile.access == .blocked }

    var body: some View {
        Menu { menu } label: { BarFace(.more) }
            .tint(OnvoColor.text)
            .accessibilityLabel(tr("inbox.more"))
    }

    @ViewBuilder
    private var menu: some View {
        Button(action: onShare) { Label(tr("profile.share"), onvo: .share) }
        Button {
            UIPasteboard.general.string = ProfileAddress.url(profile.username, site: OnvoConfig.webBaseURL).absoluteString
            app.toasts.success(tr("share.copied"))
        } label: { Label(tr("profile.copyLink"), onvo: .link) }
        if let suggested, profile.access == .open {
            Button(action: onSuggested) { Label(suggested.title, onvo: .people) }
        }
        if hasStory {
            Button(action: onAvatar) { Label(tr("profile.viewAvatar"), onvo: .personCircle) }
        }
        Divider()
        if app.isMember {
            if isBlocked {
                Button { Task { await people.setBlocked(false, profile.author) } } label: {
                    Label(tr("profile.unblock"), onvo: .hand)
                }
            } else {
                DangerButton(tr("profile.block"), onvo: .ban, action: onBlock)
            }
        }
        DangerButton(tr("profile.report"), onvo: .flag) {
            router.asMember(.general) { router.present(.report(ReportTarget(kind: .user, id: profile.id))) }
        }
    }
}

/// Buttons that share a line equally. Large text puts them below each other.
private struct ActionLine<Buttons: View>: View {
    @ViewBuilder var buttons: () -> Buttons
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: OnvoSpacing.sm)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.sm))
        layout { buttons() }
    }
}
