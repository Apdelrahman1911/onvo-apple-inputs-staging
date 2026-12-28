import PhotosUI
import SwiftUI

/// Everything that can be put on a story besides words and strokes.
struct StoryStickerSheet: View {
    enum Pick {
        case item(StoryItem.Content)
        case photo(StoryComposerModel.PhotoSource)
        case game
    }

    let pick: (Pick) -> Void
    @State private var photo: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss

    private static let emojis = """
    😂 😍 🥹 😎 🤯 😭 😈 🥳 🤩 😴 👀 🫠 🔥 💯 ✨ ⚡️ 💥 🎉 🎮 🕹️ 👾 🏆 🥇 🎯 🚀 🛸 🏎️ ⚔️ 🛡️ 💣 🎲 🧩 \
    ❤️ 🧡 💛 💚 💙 💜 🖤 💔 👑 💎 🌈 ☀️ 🌙 ⭐️ ❄️ 🌸 🌴 🌊 🐱 🐶 🦊 🐸 🦄 🐉 🍕 🍿 ☕️ 🧃 🍩 🎂 \
    👍 👎 👏 🙌 🤝 ✌️ 🤙 💪 🙏 👋 🫶 ☝️ ⬆️ ➡️ ✅ ❌ ❓ ❗️ 🎵 🎧 📸 🎬 💤 💀
    """.split(separator: " ").map(String.init)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                    tiles
                    FlowLayout(spacing: OnvoSpacing.sm, lineSpacing: OnvoSpacing.sm) {
                        ForEach(StoryBadge.allCases) { badge in StoryBadgeButton(badge: badge) { choose(.item($0)) } }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 4)], spacing: 4) {
                        ForEach(Self.emojis, id: \.self) { emoji in
                            Button { choose(.item(.emoji(emoji))) } label: {
                                Text(verbatim: emoji).font(.system(size: 36)).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
                .padding(OnvoSpacing.page)
            }
            .navigationTitle(tr("stories.editor.stickers"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Label(tr("common.close"), onvo: .close) }.tint(OnvoColor.text)
                }
            }
            .navigationDestination(for: Mentioning.self) { _ in
                StoryMentionPicker { person in choose(.item(.mention(person.username, .none))) }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onChange(of: photo) { _, item in if let item { choose(.photo { await PickedPhoto.load(item) }) } }
    }

    private struct Mentioning: Hashable {}

    private var tiles: some View {
        HStack(spacing: OnvoSpacing.sm) {
            PhotosPicker(selection: $photo, matching: .images) { tile(.image, "stories.composer.photo") }
            NavigationLink(value: Mentioning()) { tile(.mention, "stories.editor.mention") }
            Button { choose(.item(.clock(.now, .digits))) } label: { tile(.clock, "stories.editor.time") }
            Button { choose(.game) } label: { tile(.games, "stories.composer.game") }
        }
        .buttonStyle(.pressable)
    }

    private func tile(_ icon: OnvoIcon, _ title: String) -> some View {
        VStack(spacing: 6) {
            Icon(icon, size: 26)
            Text(tr(title)).onvoLabelFont(.caption, weight: .semibold).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(OnvoColor.text)
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
        .contentShape(Rectangle())
    }

    private func choose(_ next: Pick) {
        Haptics.play(.tap)
        dismiss()
        pick(next)
    }
}

private struct StoryBadgeButton: View {
    let badge: StoryBadge
    let choose: (StoryItem.Content) -> Void
    @State private var image: UIImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let content = StoryItem.Content.badge(badge, words: badge.words)
        let size = StoryItemArt.size(of: content), bleed = StoryItemArt.bleed, scale = 46 / size.height
        Button { choose(content) } label: {
            Color.clear
                .overlay {
                    if let image {
                        Image(uiImage: image).resizable().frame(width: (size.width + 2 * bleed) * scale, height: (size.height + 2 * bleed) * scale)
                    }
                }
                .frame(width: size.width * scale, height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(badge.words)
        .onAppear { if image == nil { image = StoryItemArt { _ in nil }.image(of: content, scale: displayScale * scale * 1.2) } }
    }
}

/// Finds the person whose name goes on the story.
private struct StoryMentionPicker: View {
    let pick: (Author) -> Void
    @State private var text = ""
    @State private var people: [Author] = []
    @State private var isSearching = true
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(people) { person in PersonRow(person: person, onOpen: { pick(person) }, trailing: { EmptyView() }) }
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        .overlay {
            if isSearching, people.isEmpty { ProgressView() } else if people.isEmpty {
                Text(tr("stories.editor.nobody")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            }
        }
        .navigationTitle(tr("stories.editor.mention"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(tr("people.search")))
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .task(id: text) { await search() }
    }

    private func search() async {
        isSearching = true
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty { guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return } }
        let found = try? await words.isEmpty ? app.api.users.suggested(limit: 20) : app.api.users.search(words)
        guard !Task.isCancelled else { return }
        people = found ?? []
        isSearching = false
    }
}
