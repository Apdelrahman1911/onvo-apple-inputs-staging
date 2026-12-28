import SwiftUI
import UIKit

/// What a chip says before there is anything to list, and the way to change that.
struct InboxStart: View {
    let filter: InboxFilter
    @Binding var sheet: InboxSheet?
    @Environment(AppModel.self) private var app

    var body: some View {
        switch filter {
        case .all:
            FirstConversation(onWrite: { sheet = .newMessage })
        case .chats:
            EmptyState(art: .inbox, title: tr("inbox.start.title")) {
                OnvoButton(tr("inbox.list.new"), icon: .compose) { sheet = .newMessage }
            }
        case .groups:
            EmptyState(art: .people, title: tr("inbox.filter.groups"), message: tr("inbox.start.groups")) {
                OnvoButton(tr("inbox.list.newGroup"), icon: .personPlus) { sheet = .newGroup }
            }
        case .games:
            EmptyState(art: .games, title: tr("inbox.filter.gamesLong"), message: tr("inbox.start.games")) {
                OnvoButton(tr("inbox.composer.attach"), icon: .games) { sheet = .shareGame }
            }
        case .feedback:
            EmptyState(art: .games, title: filter.title)
        case .anonymous:
            EmptyState(icon: .incognito, title: tr("inbox.filter.anonymous"), message: tr("inbox.start.anonymous")) {
                OnvoButton(tr("inbox.link.share"), icon: .link) { app.shareMine(.messageLink) }
            }
        }
    }
}

/// The whole inbox is empty: you, somebody without a name, and ONVO between you.
private struct FirstConversation: View {
    let onWrite: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(spacing: OnvoSpacing.xl) {
            if !textSize.isAccessibilitySize { faces }
            VStack(spacing: OnvoSpacing.sm) {
                Text(tr("inbox.start.title"))
                    .onvoFont(.title)
                    .foregroundStyle(OnvoColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text(tr("inbox.start.text"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                OnvoButton(tr("inbox.list.new"), icon: .compose, size: .large, fullWidth: true, action: onWrite)
                OnvoButton(tr("inbox.start.copyLink"), icon: .link, kind: .secondary, size: .large, fullWidth: true, action: copy)
                if let name = model.status?.user.username {
                    OnvoButton(tr("inbox.start.viewProfile"), kind: .plain) { router.open(Route.profile(username: name)) }
                }
            }
        }
        .frame(maxWidth: 340)
        .padding(.horizontal, OnvoSpacing.xl)
        .padding(.vertical, OnvoSpacing.xxl)
        .frame(maxWidth: .infinity)
    }

    private var faces: some View {
        let user = model.status?.user
        return HStack(spacing: -18) {
            Avatar(url: user?.avatarUrl, name: user?.displayName ?? user?.username ?? "", size: 72).cutOut()
            Image("OnvoMark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .padding(.horizontal, 17)
                .foregroundStyle(OnvoColor.onAction)
                .frame(width: 92, height: 92)
                .background(OnvoColor.action, in: Circle())
                .cutOut()
                .zIndex(1)
            GuestAvatar(size: 72).cutOut()
        }
        .accessibilityHidden(true)
    }

    private func copy() {
        guard let name = model.status?.user.username, !name.isEmpty else { return }
        UIPasteboard.general.url = MemberAddress.message(name)
        Haptics.play(.success)
        toasts.success(tr("share.copied"))
    }
}

private extension View {
    func cutOut() -> some View { background(OnvoColor.canvas, in: Circle().inset(by: -4)) }
}
