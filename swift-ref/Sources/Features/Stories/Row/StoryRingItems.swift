import SwiftUI

/// One place in the row: the ring and a short name under it.
private struct RingLabel: View {
    let face: StoryRingFace
    let name: String?
    let door: (id: String, namespace: Namespace.ID)

    var body: some View {
        VStack(spacing: 6) {
            face.storyDoor(door.id, in: door.namespace)
            if let name {
                Text(verbatim: name)
                    .onvoFont(.caption)
                    .foregroundStyle(OnvoColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center)
            }
        }
        // Names of one word get a little more room than the ring. The rings keep their distance.
        .frame(width: 76)
        .contentShape(Rectangle())
    }
}

struct PersonStoryRing: View {
    let person: StoryPerson
    let door: Namespace.ID
    let open: (StoryPerson) -> Void
    let profile: () -> Void
    let report: (Story) -> Void
    let block: () -> Void

    var body: some View {
        Button { open(person) } label: {
            RingLabel(face: StoryRingFace(user: person.user, ring: person.isSeen ? .seen : .unseen, game: person.game),
                      name: firstName, door: (person.id, door))
        }
        .buttonStyle(.pressable)
        .contextMenu {
            Button { open(person) } label: { Label(tr("stories.row.menu.view"), onvo: .eye) }
            Button(action: profile) { Label(tr("stories.viewer.profile"), onvo: .person) }
            Section {
                DangerButton(tr("stories.viewer.report"), onvo: .flag) { report(person.start) }
                DangerButton(tr("postMenu.block", ["username": person.user.username]), onvo: .ban, action: block)
            }
        }
        .accessibilityLabel(tr("stories.row.a11y.person", ["name": person.user.name]))
        .accessibilityValue(StorySpeech.value(person, isOwn: false))
        .accessibilityHint(tr("stories.row.a11y.openHint"))
    }

    private var firstName: String {
        person.user.name.split(separator: " ").first.map(String.init) ?? person.user.name
    }
}

/// The own place: the story, the way to add one, or how far a new one is.
struct OwnStoryRing: View {
    let person: StoryPerson?
    let door: Namespace.ID
    let share: (Story) -> Void
    let open: (StoryPerson) -> Void
    @Environment(StoryTray.self) private var tray
    @Environment(AppModel.self) private var app
    @State private var editing: Story?
    @State private var deleting: Story?

    private var user: Author {
        let me = app.status?.user
        return Author(id: me?.id ?? "", username: me?.username ?? "", displayName: me?.displayName, avatarUrl: me?.avatarUrl)
    }

    var body: some View {
        Button(action: tap) {
            RingLabel(face: StoryRingFace(user: user, ring: person == nil ? .own : .unseen,
                                          game: hasPlus ? nil : person?.game, progress: progress),
                      name: name, door: (user.id, door))
        }
        .buttonStyle(.pressable)
        .disabled(tray.publisher.isBusy)
        // Over the ring and not in it, because a tap on it does something else.
        .overlay(alignment: .top) { if hasPlus { plus } }
        .contextMenu { if !tray.publisher.isBusy { menu } }
        .accessibilityLabel(tr(person == nil ? "stories.add" : "stories.your"))
        .accessibilityValue(tray.publisher.isBusy ? sharing(isSpoken: true) : person.map { StorySpeech.value($0, isOwn: true) } ?? "")
        .accessibilityHint(tr(person == nil ? "stories.row.a11y.addHint" : "stories.row.a11y.openHint"))
        .sheet(item: $editing) { StoryCaptionEditor(story: $0) }
        .confirmsStoryDeletion($deleting)
    }

    @ViewBuilder
    private var menu: some View {
        if let person, let newest = person.stories.last {
            Button { open(person) } label: { Label(tr("stories.row.menu.view"), onvo: .eye) }
            Button(action: add) { Label(tr("stories.add"), onvo: .plus) }
            Button { share(newest) } label: { Label(tr("stories.viewer.share"), onvo: .share) }
            Button { editing = newest } label: { Label(tr("stories.edit"), onvo: .pencil) }
            DangerButton(tr("stories.delete"), onvo: .trash) { deleting = newest }
        } else {
            Button(action: add) { Label(tr("stories.add"), onvo: .plus) }
        }
    }

    /// Also when every place is taken: the composer offers to replace a story then.
    private var hasPlus: Bool { person != nil && !tray.publisher.isBusy }

    /// At the lower edge of the face, like the plus of an empty ring. Its touch target is larger.
    private var plus: some View {
        Button(action: add) {
            AddStoryMark(size: 25)
                .frame(width: OnvoSize.touch, height: OnvoSize.touch, alignment: .bottomTrailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.9))
        .accessibilityLabel(tr("stories.add"))
        .accessibilityHint(tr("stories.row.a11y.addHint"))
        .frame(width: 72, height: 72, alignment: .bottomTrailing)
        .transition(.scale.combined(with: .opacity))
    }

    /// Next to the words about a first story the ring needs no name of its own.
    private var name: String? {
        if tray.publisher.isBusy { return sharing(isSpoken: false) }
        if person == nil, tray.stories.value?.isEmpty == true { return nil }
        return tr("stories.your")
    }

    /// Several photos are counted. Under the ring there is only room for the numbers.
    private func sharing(isSpoken: Bool) -> String {
        guard case .uploading(let upload) = tray.publisher.phase, upload.total > 1 else { return tr("stories.composer.sharing") }
        return tr(isSpoken ? "stories.composer.uploading" : "stories.row.uploaded", ["done": upload.done, "total": upload.total])
    }

    private var progress: Double? {
        switch tray.publisher.phase {
        case .idle: nil
        case .uploading(let upload): upload.share * 0.9
        case .sharing: 0.95
        }
    }

    private func tap() { if let person { open(person) } else { add() } }
    private func add() { app.router.present(.composeStory(StoryDraft())) }
}
