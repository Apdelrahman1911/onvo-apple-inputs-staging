import SwiftUI
import UIKit

/// Writes a new post: text, one attachment, who may see it and what it is about.
struct ComposeSheet: View {
    let draft: ComposeDraft
    @Environment(AppModel.self) private var app
    @State private var model: ComposeModel?

    var body: some View {
        Group {
            if let model { ComposePage(model: model, draft: draft) } else { Color.clear }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .onAppear {
            guard model == nil else { return }
            model = ComposeModel(api: app.api, account: app.status?.user.id, toasts: app.toasts)
        }
    }
}

private struct ComposePage: View {
    private enum Picker: String, Identifiable {
        case game, invite, catalog
        var id: String { rawValue }
    }

    @Bindable var model: ComposeModel
    let draft: ComposeDraft

    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var settings
    @Environment(\.postChanges) private var changes
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var isWriting: Bool
    @State private var picker: Picker?
    @State private var showsLibrary = false
    @State private var showsCamera = false
    @State private var asksAboutDraft = false
    @State private var hasBegun = false

    var body: some View {
        page
            .readableWidth()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ComposerTools(tools: tools, space: model.space, audience: $model.audience, onPick: pick) { showsCamera = true }
                    .disabled(model.isBusy)
            }
            .background(alignment: .top) { glow }
            .composerBar(tr("compose.title"), action: tr(model.isBusy ? "compose.posting" : "compose.publish"),
                         isReady: model.canPost, isBusy: model.isBusy, canCancel: !model.isPosting, onCancel: cancel, onAction: post)
            .picksPostPhoto(library: $showsLibrary, camera: $showsCamera) { model.attach(.photo($0)) }
            .sheet(item: $picker, content: sheet)
            .uploadLimitAlert($model.uploadLimit)
            .guardsDismissal(model.asksBeforeLeaving || model.isBusy) {
                if !model.isBusy { asksAboutDraft = true }
            }
            .confirmationDialog(tr("feed.composer.draft.title"), isPresented: $asksAboutDraft, titleVisibility: .visible) {
                Button(tr("feed.composer.draft.save")) { leave() }
                Button(tr("feed.composer.draft.discard"), role: .destructive) {
                    model.discard()
                    dismiss()
                }
                Button(tr("feed.composer.draft.keep"), role: .cancel) {}
            } message: {
                Text(tr("feed.composer.draft.text"))
            }
            .task { await begin() }
            .task { if case .idle = settings.info { await settings.load() } }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { Task { await model.save() } }
            }
            // A link or a push can take the sheet away without asking.
            .onDisappear { Task { await model.close() } }
            .sensoryFeedback(.selection, trigger: model.attachment == nil)
    }

    private var page: some View {
        GeometryReader { area in
            ScrollView {
                fields
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.vertical, OnvoSpacing.md)
                    // The whole empty page is the text field.
                    .frame(minHeight: area.size.height, alignment: .top)
                    .contentShape(Rectangle())
                    .onTapGesture { isWriting = true }
                    .disabled(model.isBusy)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            if model.isRestored { restored }
            // As it is going to stand in the feed.
            HStack(alignment: .top, spacing: 10) {
                Avatar(url: app.status?.user.avatarUrl, name: name, size: PostFace.size)
                VStack(alignment: .leading, spacing: 2) {
                    FlowLayout(spacing: 6, lineSpacing: 0) {
                        Text(verbatim: name).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text).lineLimit(1)
                            .frame(minHeight: 28)
                        Icon(.chevronRight, size: 13).foregroundStyle(OnvoColor.textTertiary).frame(minHeight: 28)
                        TopicMenu(topic: $model.topic)
                    }
                    ComposerField(text: $model.text, prompt: tr("feed.composer.placeholder"))
                        .focused($isWriting)
                }
            }
            if let attachment = model.attachment {
                AttachmentPreview(attachment: attachment, progress: progress, onChangeGame: { picker = isInvitation ? .invite : .game }) {
                    model.removeAttachment()
                }
            }
            if isPrivateAccount, model.audience == .public {
                Hint(tr("feed.composer.audience.privateAccount"), icon: .lock)
            }
        }
    }

    // MARK: Around the text

    /// The post takes on the colors of what it carries.
    private var glow: some View {
        ZStack {
            if let art = model.attachment?.art {
                ArtColors(address: art.address, image: art.image, title: art.title)
                    .id(art.id)
                    .transition(.opacity)
            }
        }
        .frame(height: 460)
        .mask { LinearGradient(colors: [.black, .black.opacity(0.72), .clear], startPoint: .top, endPoint: .bottom) }
        .ignoresSafeArea()
        .onvoAnimation(OnvoMotion.layout, value: model.attachment?.art.id)
    }

    private var restored: some View {
        HStack(spacing: OnvoSpacing.xs) {
            Text(tr("feed.composer.draft.restored")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            OnvoButton(tr("feed.composer.draft.discard"), kind: .plain) { model.startOver() }
        }
        .transition(.opacity)
    }

    private var name: String { app.status?.user.displayName ?? app.status?.user.username ?? "" }

    private var isPrivateAccount: Bool { settings.info.value?.preferences?.privacyStatus == "private" }

    private var progress: Double? {
        if case .uploading(let value) = model.phase { return value }
        return nil
    }

    private var isInvitation: Bool {
        if case .game(let ref) = model.attachment { return ref.kind == .invite }
        return false
    }

    private var tools: [ComposerTools.Tool] { model.attachment == nil ? ComposerTools.Tool.allCases : [] }

    // MARK: Attachments

    private func pick(_ tool: ComposerTools.Tool) {
        switch tool {
        case .photo: showsLibrary = true
        case .game: picker = .game
        case .invite: picker = .invite
        case .catalog: picker = .catalog
        }
    }

    @ViewBuilder
    private func sheet(_ picker: Picker) -> some View {
        switch picker {
        case .game: GamePicker(allowsRooms: true) { model.attach(.game($0)) }
        case .invite: GamePicker(tr("feed.composer.inviteToPlay"), allowsRooms: true, first: .invite) { model.attach(.game($0)) }
        case .catalog: CatalogPicker { model.attach(.catalog($0)) }
        }
    }

    // MARK: Coming and going

    private func begin() async {
        guard !hasBegun else { return }
        hasBegun = true
        await model.start(with: draft)
        if draft.startsWithPhotos, model.attachment == nil {
            // While the sheet still slides in, the library does not open.
            try? await Task.sleep(for: .milliseconds(450))
            showsLibrary = true
        } else {
            isWriting = true
        }
    }

    private func cancel() {
        if model.isBusy {
            model.stopUpload()
        } else if model.asksBeforeLeaving {
            isWriting = false
            asksAboutDraft = true
        } else {
            leave()
        }
    }

    private func leave() {
        Task {
            await model.close()
            dismiss()
        }
    }

    private func post() {
        isWriting = false
        // The request outlives the sheet, so nothing here belongs to the view.
        Task { [app, changes, dismiss] in
            guard let post = await model.publish() else { return }
            Haptics.play(.success)
            changes?.announce(post, api: app.api)
            dismiss()
            app.toasts.success(tr("compose.published"), action: .init(title: tr("feed.composer.view")) {
                app.router.open(.thread(postId: post))
            })
        }
    }
}

#if DEBUG
#Preview("Compose") {
    let model = AppModel()
    ComposeSheet(draft: ComposeDraft(text: "Who is up for a round tonight?"))
        .environment(model).environment(model.router).session(model.session)
}
#endif
