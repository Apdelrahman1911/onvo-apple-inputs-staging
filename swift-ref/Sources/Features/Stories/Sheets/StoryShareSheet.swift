import SwiftUI

/// The share sheet for a story. A story is a picture already, so only its address goes out, and not everybody who gets it can open it.
struct StoryShareSheet: View {
    let story: Story
    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var settings

    private var isOwn: Bool { story.user.id == app.status?.user.id }

    var body: some View {
        ShareSheet(item: .story(story), note: note)
            .task { if isOwn { await settings.load() } }
    }

    private var note: String? {
        guard isOwn, let preferences = settings.info.value?.preferences else { return nil }
        if preferences.privacyStatus == "private" { return tr("stories.share.privateNote") }
        return AccountPreferences(preferences).safety[.storiesForGuests] ? nil : tr("stories.share.membersNote")
    }
}

#if DEBUG
#Preview("Share a story") {
    StoryShareSheet(story: StorySamples.stories[0])
        .roomPreviewSetting()
}
#endif
