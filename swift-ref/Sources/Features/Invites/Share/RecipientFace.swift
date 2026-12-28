import SwiftUI

/// A face to send to. The face itself says how it went.
struct RecipientFace: View {
    let recipient: Recipient
    let standing: RecipientStanding?
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            VStack(spacing: OnvoSpacing.sm) {
                RecipientPicture(recipient: recipient, standing: standing, size: 60)
                Text(verbatim: caption)
                    .onvoLabelFont(.caption)
                    .foregroundStyle(standing?.isDone == true ? OnvoColor.text : OnvoColor.textSecondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
            }
            .frame(width: 76)
            .padding(.vertical, OnvoSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .modifier(RecipientSpeech(recipient: recipient, standing: standing, tap: tap))
    }

    private var caption: String {
        switch standing {
        case .sent: return tr("invite.sent")
        case .waiting: return tr("invite.waiting")
        case .joined: return tr("invite.here")
        case .sending, .failed, nil: break
        }
        if case .person(let person) = recipient.kind { return person.name.split(separator: " ").first.map(String.init) ?? person.name }
        return recipient.name
    }
}

/// The same as a row, for search results and large text.
struct RecipientRow: View {
    let recipient: Recipient
    let standing: RecipientStanding?
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            HStack(spacing: OnvoSpacing.md) {
                RecipientPicture(recipient: recipient, standing: standing, size: 44)
                VStack(alignment: .leading, spacing: 1) {
                    RecipientName(recipient: recipient).foregroundStyle(OnvoColor.text)
                    if let note {
                        Text(note).onvoFont(.meta).foregroundStyle(standing == .joined ? OnvoColor.accent : OnvoColor.textSecondary).lineLimit(1)
                    } else {
                        RecipientDetail(recipient: recipient)
                    }
                }
                Spacer(minLength: OnvoSpacing.sm)
                Text(verbatim: tr(word))
                    .onvoLabelFont(.label)
                    .foregroundStyle(standing?.isDone == true ? OnvoColor.textSecondary : OnvoColor.accent)
                    .opacity(standing == .sending ? 0.4 : 1)
            }
            .padding(.vertical, 6)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .modifier(RecipientSpeech(recipient: recipient, standing: standing, tap: tap))
    }

    private var note: String? {
        switch standing {
        case .waiting: tr("invite.waiting")
        case .joined: tr("invite.here")
        case .sending, .sent, .failed, nil: nil
        }
    }

    private var word: String {
        switch standing {
        case .sent, .waiting, .joined: "invite.openChat"
        case .failed: "invite.retry"
        case .sending, nil: "invite.send"
        }
    }
}

struct RecipientName: View {
    let recipient: Recipient

    var body: some View {
        switch recipient.kind {
        case .person(let person): MemberName(person.name, badges: person.badgeMarks, style: .callout, weight: .semibold)
        case .group(let name, _, _): Text(verbatim: name).onvoFont(.callout, weight: .semibold).lineLimit(1)
        }
    }
}

/// The username, or how many people are in the group.
struct RecipientDetail: View {
    let recipient: Recipient

    var body: some View {
        Text(verbatim: text).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).lineLimit(1)
    }

    private var text: String {
        switch recipient.kind {
        case .person(let person): OnvoFormat.leftToRight("@\(person.username)")
        case .group(_, let members, _): tr("invite.group", count: members)
        }
    }
}

private struct RecipientSpeech: ViewModifier {
    let recipient: Recipient
    let standing: RecipientStanding?
    let tap: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(tr(standing?.isDone == true ? "invite.sentTo" : "invite.sendTo", ["name": recipient.name]))
            .accessibilityValue(value)
            .accessibilityHint(standing?.isDone == true ? tr("invite.openChat") : "")
            // Without its children the button would lose its action, too.
            .accessibilityAction(.default, tap)
    }

    private var value: String {
        switch standing {
        case .sending: tr("common.loading")
        case .failed: tr("invite.failed")
        case .waiting: tr("invite.waiting")
        case .joined: tr("invite.here")
        case .sent, nil: ""
        }
    }
}

struct RecipientPicture: View {
    let recipient: Recipient
    let standing: RecipientStanding?
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        face
            .opacity(standing == .sending ? 0.55 : 1)
            .frame(width: size, height: size)
            .overlay { ring }
            .overlay(alignment: .bottomTrailing) { mark }
            .onvoAnimation(OnvoMotion.pop, value: standing)
    }

    @ViewBuilder
    private var face: some View {
        switch recipient.kind {
        case .person(let person): Avatar(url: person.avatarUrl, name: person.name, size: size - 6)
        case .group(let name, _, let avatars):
            if avatars.count > 1 {
                ZStack {
                    Avatar(url: avatars[1], name: name, size: size * 0.6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    Avatar(url: avatars[0], name: name, size: size * 0.6)
                        .background(OnvoColor.sheet, in: AvatarShape(avatars[0]).inset(by: -2))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                .padding(3)
            } else {
                Avatar(url: avatars.first, name: name, size: size - 6)
            }
        }
    }

    private var shape: AvatarShape { if case .person(let person) = recipient.kind { AvatarShape(person.avatarUrl) } else { AvatarShape() } }

    @ViewBuilder
    private var ring: some View {
        switch standing {
        case .sending: SendingRing(isStill: reduceMotion, shape: shape).transition(.opacity)
        case .waiting:
            shape.strokeBorder(OnvoColor.ring, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 5])).transition(.opacity)
        case .sent, .joined: shape.strokeBorder(OnvoColor.ring, lineWidth: 2).transition(.opacity)
        case .failed: shape.strokeBorder(OnvoColor.danger, lineWidth: 2).transition(.opacity)
        case nil: EmptyView()
        }
    }

    @ViewBuilder
    private var mark: some View {
        switch standing {
        case .sent, .joined: badge(.check, color: OnvoColor.onAction, surface: OnvoColor.action)
        case .waiting: badge(.clock, color: OnvoColor.text, surface: OnvoColor.fillPressed)
        case .failed: badge(.refresh, color: .white, surface: OnvoColor.dangerFill)
        case .sending, nil: EmptyView()
        }
    }

    private func badge(_ icon: OnvoIcon, color: Color, surface: Color) -> some View {
        Icon(icon, size: 13)
            .dynamicTypeSize(.large)
            .foregroundStyle(color)
            .frame(width: 22, height: 22)
            .background(surface, in: Circle())
            .background(OnvoColor.sheet, in: Circle().inset(by: -2))
            .transition(.scale.combined(with: .opacity))
    }
}

private struct SendingRing: View {
    let isStill: Bool
    var shape = AvatarShape()
    @State private var turns = false

    var body: some View {
        shape
            .inset(by: 1)
            .trim(from: 0, to: 0.7)
            .stroke(OnvoColor.ring, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            // A square would leave its frame while it turns, so it only gets lighter and darker.
            .rotationEffect(.degrees(turns && !shape.isSquare ? 360 : 0))
            .opacity(turns && shape.isSquare ? 0.35 : 1)
            .animation(isStill ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false), value: turns)
            .onAppear { turns = true }
    }
}
