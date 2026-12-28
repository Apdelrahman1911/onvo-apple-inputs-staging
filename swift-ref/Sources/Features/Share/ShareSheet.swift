import SwiftUI

/// Sends a post, a reply, a profile, a story or a question to people here, takes its address to other apps, and makes
/// a picture of it for the places that want one.
///
///     .sheet(item: $sharing) { ShareSheet(item: $0) }
struct ShareSheet: View {
    private let item: ShareItem
    /// Said above everything else, such as who can not open the address.
    private let note: String?
    @State private var card: ShareCardModel
    @State private var path: [PictureStop]
    @State private var detent: PresentationDetent
    @Environment(AppModel.self) private var app
    private var leave = ShareExit()

    /// - Parameter opensPictures: starts with the pictures, for a button that promised one.
    init(item: ShareItem, note: String? = nil, opensPictures: Bool = false) {
        self.item = item
        self.note = note
        _card = State(initialValue: ShareCardModel(item: item))
        let first = opensPictures && item.url != nil ? ShareDesign.all(for: item.kind, hasArt: item.art != nil).first : nil
        _path = State(initialValue: first.map { [PictureStop(spot: .instagramStory, design: $0)] } ?? [])
        _detent = State(initialValue: !item.hasPicture ? .medium : first == nil && item.url != nil ? Self.start : .large)
    }

    /// People, the address and the first pictures fit without scrolling.
    private static let start = PresentationDetent.fraction(0.8)

    var body: some View {
        ShareStage(title: title, card: card, path: $path, hasRoot: item.url != nil) {
            if let note { InfoNote(note, icon: .lock).padding(.horizontal, OnvoSpacing.page) }
            if item.kind == .messageLink { MessageLinkNote().padding(.horizontal, OnvoSpacing.page) }
            if app.isMember, let url = item.url { RecipientStrip(title: tr("share.sendOnOnvo"), link: url) }
            ShareLinkRow(item: item, story: app.isMember && item.hasPicture ? addToStory : nil)
        }
        .presentationDetents(item.hasPicture ? [Self.start, .large] : [.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onChange(of: path) { _, path in if !path.isEmpty { detent = .large } }
    }

    /// The same picture that other apps get, as a story on ONVO. It is drawn while the composer opens.
    private func addToStory() {
        guard let design = ShareDesign.all(for: item.kind, hasArt: item.art != nil).first else { return }
        let card = card, viewer = app.status
        let draft = StoryDraft(photos: [{
            await card.load(viewer)
            return await card.picture(design, on: PictureSpot.instagramStory.canvas)
        }])
        leave { $0.present(.composeStory(draft)) }
    }

    private var title: String {
        switch item.kind {
        case .profile: tr("share.profileTitle")
        case .messageLink: tr("inbox.link.title")
        case .question: tr("inbox.question.shareImage")
        case .story: tr("stories.viewer.share")
        default: tr("share.title")
        }
    }
}

/// The frame of every share sheet: its own ways first, then the pictures, with the studio one step further.
struct ShareStage<Ways: View>: View {
    let title: String
    let card: ShareCardModel
    @Binding var path: [PictureStop]
    /// Without an address there is nothing to choose but the picture.
    var hasRoot = true
    @ViewBuilder let ways: () -> Ways
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if hasRoot {
                    root
                } else if let stop = ShareDesign.all(for: card.item.kind, hasArt: false).first {
                    PictureStudio(card: card, start: PictureStop(spot: .instagramStory, design: stop)).toolbar { close }
                }
            }
            .navigationDestination(for: PictureStop.self) { PictureStudio(card: card, start: $0) }
        }
        .task { await card.load(app.status) }
    }

    private var root: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                ways()
                if card.item.hasPicture { PictureShelf(card: card) { path = [$0] } }
            }
            .padding(.top, OnvoSpacing.sm)
            .padding(.bottom, OnvoSpacing.xl)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(OnvoColor.sheet)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { close }
    }

    private var close: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { dismiss() } label: { Image(onvo: .close) }.accessibilityLabel(tr("common.close")).tint(OnvoColor.text)
        }
    }
}
