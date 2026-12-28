import SwiftUI

/// Who did what, when, and what it is about.
struct NoticeRow: View {
    let notice: AppNotification
    /// The picture ONVO shows for people without an account.
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            NoticeFaces(notice: notice)
            VStack(alignment: .leading, spacing: 3) {
                if notice.destination == nil {
                    Text(tr("notif.unavailable")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                } else {
                    NoticeSentence(notice: notice)
                    if let quote = notice.quote {
                        Text(verbatim: quote).onvoFont(.label, weight: .regular).foregroundStyle(OnvoColor.textSecondary).lineLimit(2)
                    }
                }
                Text(verbatim: notice.time).onvoFont(.meta).foregroundStyle(OnvoColor.textTertiary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                if let media = notice.targetMediaUrl, !textSize.isAccessibilitySize {
                    RemoteImage(media, targetSize: CGSize(width: 44, height: 44))
                        .frame(width: 44, height: 44)
                        .onvoCorners(OnvoRadius.md)
                        .artEdge(OnvoRadius.md)
                }
                Circle().fill(OnvoColor.ring).frame(width: 7, height: 7).opacity(notice.state == .read ? 0 : 1)
            }
            .frame(minHeight: 42)
        }
        .padding(.vertical, OnvoSpacing.md)
        .frame(minHeight: 72)
        .contentShape(Rectangle())
        .onvoAnimation(OnvoMotion.fade, value: notice.state)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notice.spoken)
        .accessibilityValue(notice.state == .read ? "" : tr("alerts.unread"))
        .accessibilityAddTraits(.isButton)
    }
}

/// What happened, with the badges of the person in the middle of the sentence.
private struct NoticeSentence: View {
    let notice: AppNotification
    @State private var logo: UIImage?
    @ScaledMetric(relativeTo: .callout) private var unit: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale

    private var marks: [BadgeMark] { notice.people == 1 && !notice.isGuest ? notice.actors.first?.badgeMarks ?? [] : [] }
    private var business: Affiliation? { marks.compactMap(\.business).first }
    private var size: CGFloat { MemberName.sealSize(for: .callout) * unit }

    var body: some View {
        let seals = marks.map { $0.inline(size: size, text: OnvoTextStyle.callout.size * unit, logo: logo, scheme: scheme, scale: scale) }
        notice.sentence(at: textSize, seals: seals.first.map { seals.dropFirst().reduce($0) { $0 + Text(verbatim: "\u{202F}") + $1 } })
            .foregroundStyle(OnvoColor.text)
            .task(id: business) { logo = await BadgeImage.logo(business, size: size, scale: scale) }
    }
}

/// One or two faces with the icon of what happened.
private struct NoticeFaces: View {
    let notice: AppNotification

    var body: some View {
        if notice.destination == nil {
            symbol(.bellOff)
        } else {
            faces
                .frame(width: 42, height: 42)
                .overlay(alignment: .bottomTrailing) { NoticeMark(notice: notice).padding(.trailing, -5).padding(.bottom, -5) }
        }
    }

    @ViewBuilder
    private var faces: some View {
        if notice.isGuest {
            GuestAvatar(size: 42)
        } else if notice.actors.count > 1 {
            ZStack {
                Avatar(url: notice.actors[1].avatarUrl, name: notice.actors[1].name, size: 29)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                Avatar(url: notice.actors[0].avatarUrl, name: notice.actors[0].name, size: 29)
                    .background(OnvoColor.card, in: AvatarShape(notice.actors[0].avatarUrl).inset(by: -2))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        } else if let person = notice.actors.first {
            Avatar(url: person.avatarUrl, name: person.name, size: 42)
        } else {
            symbol(.person)
        }
    }

    private func symbol(_ icon: OnvoIcon) -> some View {
        Image(onvo: icon).resizable().scaledToFit()
            .frame(width: 20, height: 20)
            .foregroundStyle(OnvoColor.textSecondary)
            .frame(width: 42, height: 42)
            .background(OnvoColor.fill, in: Circle())
    }
}

/// The small round sign of the kind.
private struct NoticeMark: View {
    let notice: AppNotification

    var body: some View {
        Image(onvo: notice.icon, filled: true).resizable().scaledToFit()
            .frame(width: 12, height: 12)
            .foregroundStyle(colors.glyph)
            .frame(width: 22, height: 22)
            .background(colors.disc, in: Circle())
            .background(OnvoColor.card, in: Circle().inset(by: -2))
    }

    private var colors: (disc: Color, glyph: Color) {
        switch notice.kind {
        case .like, .storyLike: (OnvoColor.heart, .white)
        case .repost: (OnvoColor.repost, OnvoColor.canvas)
        case .gameComment, .roomReady, .plusGift, .crewInvite, .crewJoined: (OnvoColor.action, OnvoColor.onAction)
        default: (OnvoColor.text, OnvoColor.canvas)
        }
    }
}
