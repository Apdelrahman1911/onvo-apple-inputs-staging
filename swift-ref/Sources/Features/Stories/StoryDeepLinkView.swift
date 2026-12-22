import SwiftUI

/// Identifiable wrapper so a `String` story id can drive a `.fullScreenCover(item:)`.
struct StoryDeepLinkTarget: Identifiable, Equatable {
    let id: String
}

/// Opens a single story full-screen from a story-activity push. The notification
/// recipient is the story's owner, so this fetches that one story by id, seeds a
/// throwaway `StoriesModel` with it, and shows the normal viewer (`isOwn == true`,
/// so it presents the owner's viewers/edit/delete bar). A deleted or just-expired
/// story 404s → we dismiss silently.
struct StoryDeepLinkView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let storyId: String

    @State private var seeded: StoriesModel?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let seeded {
                StoryViewerScreen(stories: seeded, startGroupIndex: 0)
            } else if !failed {
                ProgressView().tint(.white)
            }
        }
        .task {
            if let story = try? await model.api.stories.get(storyId: storyId) {
                seeded = StoriesModel(seed: [story])
            } else {
                failed = true
                dismiss()
            }
        }
    }
}
