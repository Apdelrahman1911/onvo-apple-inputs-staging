import SwiftUI

/// The face with its story, and how it opens.
struct ProfileFace: View {
    let person: Author
    let isSmall: Bool
    let story: StoryRing.State?
    let onStory: () -> Void
    /// Only on the own face.
    var onAdd: (() -> Void)?

    @Namespace private var pictures
    @State private var viewer: MediaViewerRequest?

    private var size: CGFloat { isSmall ? 84 : 118 }
    private var picture: MediaItem? {
        // Accounts without a photo get a drawing of the site, which is nothing to look at.
        guard let address = person.avatarUrlLarge ?? person.avatarUrl, address.hasPrefix("http") else { return nil }
        return MediaItem(address, label: person.name)
    }

    var body: some View {
        Button { story == nil ? open() : onStory() } label: { face }
            .buttonStyle(.pressable)
            .disabled(story == nil && picture == nil)
            .contextMenu {
                if story != nil, picture != nil {
                    Button(action: open) { Label(tr("profile.viewAvatar"), onvo: .personCircle) }
                }
            }
            .accessibilityLabel(story == nil ? tr("profile.viewAvatar") : tr("profile.story", ["username": person.username]))
            .mediaViewer($viewer, from: pictures)
            .overlay(alignment: .bottomTrailing) { add }
    }

    @ViewBuilder
    private var add: some View {
        if let onAdd {
            Button(action: onAdd) {
                Icon(.plus, size: 16)
                    .foregroundStyle(OnvoColor.onAction)
                    .frame(width: 28, height: 28)
                    .background(OnvoColor.action, in: Circle())
                    .overlay { Circle().strokeBorder(OnvoColor.canvas, lineWidth: 2).padding(-2) }
                    .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                    .contentShape(Circle())
            }
            .buttonStyle(.pressable)
            .offset(x: 6, y: 6)
            .accessibilityLabel(tr("stories.add"))
        }
    }

    @ViewBuilder
    private var face: some View {
        let avatar = Avatar(url: person.avatarUrlLarge ?? person.avatarUrl, name: person.name, size: size,
                            fallbackURL: person.avatarUrl, ring: story)
            .background { AvatarShape(person.avatarUrl).fill(.black.opacity(0.5)).blur(radius: 18).offset(y: 8).padding(8) }
            .contentShape(AvatarShape(person.avatarUrl))
        if let picture { avatar.mediaViewerSource(picture.id, in: pictures) } else { avatar }
    }

    private func open() { viewer = picture.flatMap { MediaViewerRequest([$0]) } }
}

/// Name with seals, handle and flag.
struct ProfileName: View {
    let person: Author
    let marks: [BadgeMark]
    let country: OnvoCountry?

    @Environment(AppModel.self) private var app
    @State private var explained: BadgeMark?

    var body: some View {
        VStack(spacing: 3) {
            name
            HStack(spacing: OnvoSpacing.sm) {
                Text(verbatim: OnvoFormat.leftToRight("@\(person.username)"))
                    .onvoFont(.callout, weight: .medium)
                    .foregroundStyle(OnvoColor.glowText)
                    .contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration: 0.5, perform: copy, onPressingChanged: nil)
                    .accessibilityAction(named: tr("games.replies.copy"), copy)
                if let country {
                    let label = tr("profile.country", ["country": country.name()])
                    CountryFlag(country).accessibilityLabel(label)
                }
            }
        }
        .sheet(item: $explained) { BadgeSheet(person: person, marks: marks, shown: $0) }
    }

    @ViewBuilder
    private var name: some View {
        let label = MemberName(person.name, badges: marks, style: .title, wraps: true)
            .foregroundStyle(OnvoColor.text)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .autoDirection(person.name)
        if let first = marks.first {
            // The seals sit inside the text, so the whole name is the target.
            Button { explained = first } label: { label.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
        } else {
            label.accessibilityAddTraits(.isHeader)
        }
    }

    private func copy() {
        UIPasteboard.general.string = "@\(person.username)"
        Haptics.play(.success)
        app.toasts.success(tr("profile.handleCopied"))
    }
}

extension BadgeMark: Identifiable {
    var id: String { "\(artwork.rawValue)/\(meaning.rawValue)" }
}
