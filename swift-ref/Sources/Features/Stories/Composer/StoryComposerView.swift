import AVFoundation
import PhotosUI
import SwiftUI

/// Makes a new story: a photo, a game or words, with drawings, stickers and looks on top. It
/// covers the screen, because a story does, and because a sheet would move with every finger.
struct StoryComposerView: View {
    let draft: StoryDraft
    @Environment(AppModel.self) private var app

    var body: some View {
        StoryComposer(draft: draft, model: StoryComposerModel(account: app.status?.user.id))
    }
}

private struct StoryComposer: View {
    let draft: StoryDraft
    @State private var model: StoryComposerModel
    @State private var isReady = false
    @State private var picksGame = false
    @State private var picksPhotos = false
    @State private var picksBackground = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var backgroundItem: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var cameraIsOff = false
    @State private var asksToDiscard = false
    @State private var asksToReplace = false
    @Environment(AppModel.self) private var app
    @Environment(StoryTray.self) private var tray
    @Environment(InviteBoard.self) private var invites
    @Environment(MembershipStore.self) private var membership
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    init(draft: StoryDraft, model: @autoclosure @escaping () -> StoryComposerModel) {
        self.draft = draft
        _model = State(wrappedValue: model())
    }

    private var live: [Story] { tray.own(app.status?.user.id) }
    private var places: StoryPlaces { membership.storyPlaces(live: live.count) }
    /// The story that has to make room for this one.
    private var current: Story? { places.replaces ? live.first : nil }
    /// How many photos can still be added to the first one.
    private var room: Int { places.free - model.roll.count }
    /// While nobody knows the plan, the server decides.
    private var hasTooMany: Bool { model.kind == .photo && !places.isUnknown && model.roll.count > places.free }

    var body: some View {
        GeometryReader { screen in
            NavigationStack {
                ZStack {
                    if model.isBegun {
                        StoryEditor(model: model, places: places, live: live, hasTooMany: hasTooMany, top: screen.safeAreaInsets.top,
                                    isBusy: tray.publisher.isBusy, actions: actions)
                            .transition(.opacity)
                    } else if isReady {
                        start.transition(.opacity)
                    }
                }
                .onvoAnimation(OnvoMotion.fade, value: model.isBegun)
            }
        }
        .background { (model.isBegun ? Color.black : OnvoColor.canvas).ignoresSafeArea() }
        .sheet(isPresented: $picksGame) {
            GamePicker(allowsRooms: !model.isBegun || model.kind == .game) { model.pick($0) }
        }
        .photosPicker(isPresented: $picksPhotos, selection: $photoItems, maxSelectionCount: max(1, room),
                      selectionBehavior: .ordered, matching: .images)
        .onChange(of: photoItems) { _, items in
            if !items.isEmpty { load(items) }
        }
        // On a view of its own: one view presents one thing at a time.
        .background { Color.clear.photosPicker(isPresented: $picksBackground, selection: $backgroundItem, matching: .images) }
        .onChange(of: backgroundItem) { _, item in
            guard let item else { return }
            backgroundItem = nil
            Task { await model.add([{ await PickedPhoto.load(item) }]) }
        }
        .fullScreenCover(isPresented: $showsCamera) { ProfileCamera { photo in Task { await model.add([{ photo }]) } }.ignoresSafeArea() }
        .modifier(StoryComposerQuestions(asksToDiscard: $asksToDiscard, asksToReplace: $asksToReplace, cameraIsOff: $cameraIsOff,
                                         photoFailed: $model.photoFailed, discard: discard, keep: keep, replace: { Task { await send() } },
                                         openSettings: openSettings))
        .accessibilityAction(.escape, leave)
        .task { await begin() }
        // How many stories may run depends on the plan.
        .task { await membership.start(for: app) }
        // A place gets free when a story ends, also while this is open.
        .task(id: tray.nextTurn) { await tray.keepUp() }
        .onChange(of: tray.publisher.published) { model.draftIsFree() }
        .task(id: model.shownGame?.id) { if let id = model.shownGame?.id { await invites.games.load(id) } }
        .onChange(of: phase) { _, phase in if phase != .active { Task { await model.save() } } }
        // A link or a push can take the page away without asking.
        .onDisappear { Task { await model.save() } }
    }

    // MARK: The first page

    private var start: some View {
        VStack(spacing: 0) {
            if places.isFull || model.problem != nil {
                StoryComposerNotice(live: live, places: places, hasTooMany: false, problem: model.problem)
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.top, OnvoSpacing.sm)
                    .readableWidth()
            }
            StoryStartPage(pickPhotos: { picksPhotos = true }, write: { model.write() }, pickGame: { picksGame = true },
                           openCamera: { Task { await openCamera() } })
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(tr("stories.newTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: leave) { Label(tr("common.close"), onvo: .close) }.tint(OnvoColor.text)
            }
        }
    }

    // MARK: Actions

    private var actions: StoryEditorActions {
        StoryEditorActions(
            close: leave,
            share: { if current == nil { Task { await send() } } else { asksToReplace = true } },
            pickGame: { picksGame = true },
            pickPhotos: { picksPhotos = true },
            pickBackground: { picksBackground = true },
            openCamera: { Task { await openCamera() } })
    }

    private func begin() async {
        if let game = draft.game { invites.games.keep(game) }
        let problem = StoryShipping.takeProblem()
        await model.start(with: draft, problem: problem, restores: !tray.publisher.isBusy)
        isReady = true
        // A game that is gone needs another one. Otherwise nothing opens by itself.
        if problem?.needsOtherGame == true, model.kind == .game { picksGame = true }
        await tray.refresh()
    }

    private func send() async {
        // A second tap while the picture is drawn.
        guard !model.isPreparing else { return }
        guard let parcel = await model.parcel(replacing: current?.id, longest: places.days) else { return Haptics.play(.failure) }
        StoryShipping.send(parcel, app: app)
        dismiss()
    }

    private func leave() {
        guard !model.isPreparing else { return }
        if model.asksBeforeLeaving { asksToDiscard = true } else { discard() }
    }

    private func discard() {
        model.discard()
        dismiss()
    }

    /// The draft waits here for a day.
    private func keep() {
        Task {
            await model.save()
            dismiss()
        }
    }

    private func load(_ items: [PhotosPickerItem]) {
        // Picking the same photo again must count as a change.
        photoItems = []
        Task { await model.add(items.map { item in { await PickedPhoto.load(item) } }) }
    }

    private func openCamera() async {
        if await AVCaptureDevice.requestAccess(for: .video) { showsCamera = true } else { cameraIsOff = true }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}

/// The questions of the composer, in one place.
private struct StoryComposerQuestions: ViewModifier {
    @Binding var asksToDiscard: Bool
    @Binding var asksToReplace: Bool
    @Binding var cameraIsOff: Bool
    @Binding var photoFailed: Bool
    let discard: () -> Void
    let keep: () -> Void
    let replace: () -> Void
    let openSettings: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog(tr("stories.composer.discardTitle"), isPresented: $asksToDiscard, titleVisibility: .visible) {
                Button(tr("stories.editor.saveDraft"), action: keep)
                Button(tr("stories.composer.discard"), role: .destructive, action: discard)
                Button(tr("stories.composer.keep"), role: .cancel) {}
            }
            .alert(tr("stories.composer.replaceTitle"), isPresented: $asksToReplace) {
                Button(tr("stories.composer.replace"), role: .destructive, action: replace)
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: {
                Text(tr("stories.composer.replaceBody"))
            }
            .alert(tr("stories.composer.cameraOffTitle"), isPresented: $cameraIsOff) {
                Button(tr("stories.composer.openSettings"), action: openSettings)
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: {
                Text(tr("stories.composer.cameraOffBody"))
            }
            .alert(tr("stories.composer.photoError"), isPresented: $photoFailed) {
                Button(tr("common.close"), role: .cancel) {}
            }
    }
}

#if DEBUG
#Preview("New story") {
    StoryComposerView(draft: StoryDraft(game: RoomSamples.game)).roomPreviewSetting()
}
#endif
