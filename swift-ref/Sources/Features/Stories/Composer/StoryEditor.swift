import SwiftUI

/// What the editor asks of the page around it.
struct StoryEditorActions {
    let close: () -> Void
    let share: () -> Void
    let pickGame: () -> Void
    let pickPhotos: () -> Void
    let pickBackground: () -> Void
    let openCamera: () -> Void
}

/// The story fills the screen. Tools change what the bars around it offer, one at a time.
struct StoryEditor: View {
    @Bindable var model: StoryComposerModel
    let places: StoryPlaces
    let live: [Story]
    let hasTooMany: Bool
    /// The height of the status bar. The canvas begins below it, as in the viewer.
    let top: CGFloat
    let isBusy: Bool
    let actions: StoryEditorActions

    enum Tool: Equatable { case none, draw, look, write(String?) }

    @State private var tool = Tool.none
    @State private var pen = StoryPen()
    @State private var text = StoryText()
    @State private var showsStickers = false
    @State private var isHeld = false
    @State private var isDrawing = false
    @State private var barHeight: CGFloat = 64
    @State private var faces = StoryItemFaces()
    @FocusState private var writesCaption: Bool
    @Environment(AppModel.self) private var app
    @Environment(InviteBoard.self) private var invites

    private var game: Game? { model.shownGame.flatMap { invites.games.game($0.id) } }
    private var hasStrip: Bool { model.roll.count > 1 || (!model.roll.isEmpty && places.free > 1) }
    private var isWriting: Bool { if case .write = tool { true } else { false } }

    var body: some View {
        GeometryReader { proxy in
            let canvas = canvasSize(in: proxy.size)
            ZStack(alignment: .top) {
                Color.black
                VStack(spacing: 0) {
                    StoryCanvas(model: model, size: canvas, faces: faces, pen: tool == .draw ? pen : nil, hidden: hidden, isWriting: isWriting,
                                isOpen: tool == .none || tool == .look,
                                isHeld: $isHeld, onDraw: { isDrawing = $0 }, write: write)
                        .overlay(alignment: .leading) { widths }
                        .overlay(alignment: .bottom) {
                            if tool == .draw, !isDrawing { StoryColorRow(color: $pen.color).padding(.bottom, OnvoSpacing.sm).transition(.opacity) }
                        }
                        .overlay(alignment: .top) { notice }
                    if hasStrip {
                        StoryPhotoStrip(model: model, room: max(0, places.free - model.roll.count), pickPhotos: actions.pickPhotos,
                                        openCamera: actions.openCamera)
                            .padding(.horizontal, OnvoSpacing.page)
                            // The tools need its place, and the canvas keeps its size.
                            .opacity(tool == .none ? 1 : 0)
                            .allowsHitTesting(tool == .none)
                    }
                }
                .padding(.top, top)
                .animation(OnvoMotion.fade, value: isDrawing)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .ignoresSafeArea(.keyboard)
        .overlay(alignment: .bottom) { bar }
        .overlay {
            if isWriting {
                GeometryReader { proxy in StoryTextStage(text: $text, zoom: min(proxy.size.width, 480) / StoryArt.canvas.width, done: finish) }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .toolbar { bars }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsStickers) { StoryStickerSheet(pick: put).environment(\.colorScheme, .dark) }
        .onvoAnimation(OnvoMotion.control, value: tool)
        .task(id: cover) { if model.kind == .game { await model.show(cover: cover) } }
        .onAppear { if model.kind == .text, !model.hasContent { write(nil) } }
    }

    /// 9:16, or as much of it as there is room for.
    private func canvasSize(in space: CGSize) -> CGSize {
        let height = space.height - top - 64 - (hasStrip ? StoryStrip.thumb.height + 2 * OnvoSpacing.sm : 0)
        let width = max(1, min(space.width, height * 9 / 16))
        return CGSize(width: width, height: width * 16 / 9)
    }

    /// The picture of the game that was chosen for it.
    private var cover: String? {
        guard model.kind == .game, let ref = model.game else { return nil }
        let images = invites.games.game(ref.id)?.images ?? []
        return images.indices.contains(ref.shot) ? images[ref.shot] : ref.image ?? images.first
    }

    private var hidden: String? { if case .write(let id) = tool { id } else { nil } }

    // MARK: The bar of the system

    @ToolbarContentBuilder
    private var bars: some ToolbarContent {
        switch tool {
        case .none:
            ToolbarItem(placement: .topBarLeading) {
                Button(action: actions.close) { Label(tr("common.close"), onvo: .close) }.tint(.white)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { write(nil) } label: { Label(tr("stories.composer.text"), onvo: .text) }.tint(.white)
                Button { tool = .draw } label: { Label(tr("stories.editor.draw"), onvo: .scribble) }.tint(.white)
                Button { showsStickers = true } label: { Label(tr("stories.editor.stickers"), onvo: .sticker) }.tint(.white)
                Button { tool = .look } label: { Label(tr("stories.editor.look"), onvo: .wand) }.tint(.white)
                more
            }
        case .draw:
            ToolbarItem(placement: .topBarLeading) {
                Button { model.art.strokes.removeLast() } label: { Label(tr("stories.editor.undo"), onvo: .undo) }
                    .tint(.white)
                    .disabled(model.art.strokes.isEmpty)
            }
            done { tool = .none }
        case .look:
            done { tool = .none }
        case .write:
            ToolbarItemGroup(placement: .topBarLeading) {
                Button { change { $0.side = $0.side.next } } label: { Label(tr("stories.editor.align"), onvo: alignment) }.tint(.white)
                Button { change { $0.plate = $0.plate.next } } label: { Label(tr("stories.editor.plate"), onvo: .textPlate) }.tint(.white)
            }
            done(finish)
        }
    }

    private func done(_ action: @escaping () -> Void) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: action) { Label(tr("common.done"), onvo: .check) }.prominentBarButton().foregroundStyle(OnvoColor.onAction)
        }
    }

    private var alignment: OnvoIcon {
        switch text.side {
        case .center: .alignCenter
        case .leading: .alignLeft
        case .trailing: .alignRight
        }
    }

    private var more: some View {
        Menu {
            if model.kind == .photo, model.photo != nil {
                Button { model.fits.toggle() } label: {
                    Label(tr(model.fits ? "stories.composer.fill" : "stories.composer.fit"), onvo: model.fits ? .expand : .minimize)
                }
            }
            if let ref = model.shownGame {
                Button(action: actions.pickGame) { Label(tr("stories.editor.changeGame"), onvo: .games) }
                if model.kind == .game, ref.kind != .room, game?.manifest.isMultiplayer == true {
                    Picker(tr("invite.as"), selection: Binding(get: { ref.kind }, set: { kind in MainActor.assumeIsolated { model.use(kind: kind) } })) {
                        Label(tr("invite.as.game"), onvo: .games).tag(GameShareKind.game)
                        Label(tr("invite.as.play"), onvo: .personPlus).tag(GameShareKind.invite)
                    }
                }
                Button { model.removeGame() } label: { Label(tr("stories.editor.removeGame"), onvo: .close) }
            } else {
                Button(action: actions.pickGame) { Label(tr("stories.composer.pickGame"), onvo: .games) }
            }
            if let longest = places.days, longest > 1 {
                Picker(selection: $model.days) {
                    ForEach(1...longest, id: \.self) { Text(tr("stories.composer.days", count: $0)).tag($0) }
                } label: { Label(tr("stories.composer.duration"), onvo: .clock) }
                    .pickerStyle(.menu)
            }
            Button { Task { await keep() } } label: { Label(tr("stories.editor.save"), onvo: .download) }
            if model.kind == .photo, let id = model.roll.selected {
                DangerButton(tr("stories.composer.removePhoto"), onvo: .trash) { model.remove(id) }
            }
        } label: { Label(tr("stories.viewer.options"), onvo: .more) }
            .tint(.white)
    }

    // MARK: Around the canvas

    @ViewBuilder
    private var bar: some View {
        switch tool {
        case .none: share.transition(.opacity)
        case .draw: StoryBrushBar(pen: $pen).frame(height: 64).transition(.opacity)
        case .look:
            StoryLookStrip(model: model, covers: game?.images ?? [], pickPhoto: actions.pickBackground)
                .padding(.top, 34)
                .padding(.bottom, OnvoSpacing.xs)
                .background { LinearGradient(colors: [.black.opacity(0), .black.opacity(0.85), .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
                .transition(.opacity)
        case .write: EmptyView()
        }
    }

    private var share: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            HStack(alignment: .bottom, spacing: OnvoSpacing.sm) {
                HStack(alignment: .bottom, spacing: 0) {
                    GrowingTextField(text: $model.caption, prompt: prompt, lines: 1...4)
                        .autoDirection(model.caption)
                        .focused($writesCaption)
                        .padding(.vertical, 11)
                        .padding(.horizontal, OnvoSpacing.lg)
                    if model.left <= 50 {
                        Text(verbatim: OnvoFormat.leftToRight("\(model.left)"))
                            .onvoFont(.caption)
                            .monospacedDigit()
                            .foregroundStyle(model.left < 0 ? OnvoColor.danger : .white.opacity(0.7))
                            .padding(.trailing, OnvoSpacing.md)
                            .padding(.bottom, 14)
                            .accessibilityLabel(tr("stories.a11y.charactersLeft", ["count": model.left]))
                    }
                }
                .background(.white.opacity(0.14), in: RoundedRectangle.onvo(22))
                if writesCaption {
                    IconButton(.check, label: tr("common.done"), surface: .fill, size: 44) { writesCaption = false }
                } else {
                    OnvoButton(shareTitle, isLoading: model.isPreparing || isBusy) { actions.share() }
                        .disabled(!canShare)
                        .fixedSize()
                }
            }
            if !NetworkStatus.shared.isOnline { Hint(tr("stories.composer.offline"), icon: .offline) }
        }
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.vertical, 10)
        .background(writesCaption ? Color.black.opacity(0.8) : .clear)
        .readableWidth()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onvoAnimation(OnvoMotion.control, value: writesCaption)
    }

    /// An invitation asks for something else than a photo.
    private var prompt: String {
        guard model.kind == .game else { return tr("stories.captionPlaceholder") }
        return switch model.game?.kind {
        case .invite: tr("invite.ask.play")
        case .room: tr("invite.ask.room")
        case .game, nil: tr("invite.ask.game")
        }
    }

    private var canShare: Bool {
        model.canShare && NetworkStatus.shared.isOnline && !isBusy && !(places.isFull && !places.replaces) && !hasTooMany
    }

    private var shareTitle: String {
        model.roll.count > 1 && model.kind == .photo ? tr("stories.editor.shareSeveral", ["count": model.roll.count]) : tr("stories.editor.share")
    }

    @ViewBuilder
    private var widths: some View {
        if tool == .draw, !isDrawing {
            StoryWidthSlider(value: $pen.width, range: StoryPen.widths, label: tr("stories.editor.brushSize")).padding(.leading, 2).transition(.opacity)
        }
    }

    /// Why it can not go out, below the buttons of the bar.
    @ViewBuilder
    private var notice: some View {
        if tool == .none, !isHeld, model.problem != nil || hasTooMany || (places.isFull && !places.replaces) {
            StoryComposerNotice(live: live, places: places, hasTooMany: hasTooMany && model.roll.count > 1, problem: model.problem)
                .background(OnvoColor.sheet, in: RoundedRectangle.onvo(OnvoRadius.xl))
                .padding(.horizontal, OnvoSpacing.md)
                .padding(.top, 62)
                .transition(.opacity)
        }
    }

    // MARK: Actions

    private func change(_ change: (inout StoryText) -> Void) {
        Haptics.play(.select)
        change(&text)
    }

    private func write(_ id: String?) {
        if writesCaption { return writesCaption = false }
        // New words begin the way the last ones looked.
        if let id, let old = model.art[id]?.text { text = old } else { text.words = "" }
        tool = .write(id)
    }

    private func finish() {
        guard case .write(let id) = tool else { return }
        model.write(text, in: id)
        tool = .none
    }

    private func put(_ pick: StoryStickerSheet.Pick) {
        switch pick {
        case .item(let content): withOnvoAnimation(OnvoMotion.pop) { _ = model.add(content) }
        case .photo(let source): Task { await model.addLayer(source) }
        case .game:
            // The sheet has to be gone before the next one can come.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                actions.pickGame()
            }
        }
    }

    private func keep() async {
        guard let file = await model.picture(), let image = UIImage(data: file) else { return app.toasts.error(tr("media.saveFailed")) }
        await app.toasts.save(image, denied: tr("media.photosDenied"))
    }
}
