import SwiftUI

/// The story as others are going to see it, and the place where it is made.
struct StoryCanvas: View {
    let model: StoryComposerModel
    let size: CGSize
    let faces: StoryItemFaces
    /// Nil while nobody draws.
    let pen: StoryPen?
    /// The words that are being written right now.
    let hidden: String?
    let isWriting: Bool
    /// Things can be moved.
    let isOpen: Bool
    @Binding var isHeld: Bool
    let onDraw: (Bool) -> Void
    let write: (String?) -> Void
    @State private var held: StoryItem?
    @State private var guides = StoryGuides()
    @State private var isOverTrash = false
    @Environment(InviteBoard.self) private var invites

    /// The trash waits here, in units of the canvas.
    private static let trash = CGPoint(x: StoryArt.canvas.width / 2, y: StoryArt.canvas.height - 64)

    private var zoom: CGFloat { size.width / StoryArt.canvas.width }

    var body: some View {
        ZStack {
            picture
                .contentShape(Rectangle())
                .onTapGesture { if isOpen { write(nil) } }
                .modifier(StoryCanvasSpeech(model: model))
            StoryInkBoard(strokes: model.art.strokes, pen: pen, onStart: { onDraw(true) }, onStroke: { stroke in
                model.art.strokes.append(stroke)
                onDraw(false)
            })
            .accessibilityHidden(true)
            if isNew { hint }
            lines
            StoryItemLayer(items: model.art.items, layers: model.layers, faces: faces, zoom: zoom, hidden: hidden,
                           fading: isOverTrash ? held?.id : nil)
                .accessibilityHidden(true)
            StoryShade(hasWords: hasFront).opacity(pen == nil && !isHeld ? 1 : 0)
            front
                .frame(width: StoryArt.canvas.width, height: StoryArt.canvas.height)
                .scaleEffect(zoom)
                .frame(width: size.width, height: size.height)
                .allowsHitTesting(false)
                .opacity(pen == nil && !isHeld ? 1 : 0)
            if isOpen { touches }
            if isHeld { bin }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
        .overlay { RoundedRectangle.onvo(OnvoRadius.card).strokeBorder(.white.opacity(0.08), lineWidth: 0.5).allowsHitTesting(false) }
        .foregroundStyle(.white)
        .animation(OnvoMotion.fade, value: isHeld)
        .animation(OnvoMotion.fade, value: pen == nil)
    }

    // MARK: Behind everything

    private var picture: some View {
        ZStack {
            StoryGradient(model.kind == .text ? model.background : .ink)
            switch model.kind {
            case .text: EmptyView()
            case .game:
                if let cover = model.colored ?? model.cover {
                    Image(uiImage: cover).resizable().scaledToFill().frame(width: size.width, height: size.height).clipped().transition(.opacity)
                }
            case .photo:
                if let photo = model.photo {
                    // It keeps the frame of the photo, also while the whole of it is shown.
                    CropCanvas(image: model.colored ?? photo, geometry: CropGeometry(screen: size, aspect: size.width / size.height, top: 0, bottom: 0, side: 0),
                               controller: model.crop, part: model.roll.current?.part)
                        .allowsHitTesting(!model.fits && pen == nil)
                    if model.fits { StoryPhoto(image: model.colored ?? photo, fills: false) }
                } else {
                    ProgressView().tint(.white)
                }
            }
        }
    }

    /// An empty background says what to do with it.
    private var isNew: Bool { model.kind == .text && model.art.items.isEmpty && model.art.strokes.isEmpty && model.caption.isEmpty && !isWriting && pen == nil }

    private var hint: some View {
        Text(tr("stories.editor.tapToType")).onvoFont(.title2).foregroundStyle(.white.opacity(0.6)).allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: In front

    private var hasFront: Bool { !model.caption.isEmpty || model.shownGame != nil }

    /// What the viewer writes over the picture by itself, in the place where it will stand.
    private var front: some View {
        VStack(spacing: OnvoSpacing.lg) {
            Spacer(minLength: 0)
            if !model.caption.isEmpty { StoryWords(text: model.caption) }
            if let game = model.shownGame { GameShareCard(ref: game, source: nil, size: .story, onRemove: {}).id(game) }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.bottom, OnvoSpacing.xl)
        .dynamicTypeSize(.large)
    }

    // MARK: Moving

    private var touches: some View {
        StoryItemTouches(zoom: zoom, find: { point in
            model.art.item(at: point) { faces.size(of: $0.content) }?.id
        }, began: { id in
            guard let item = model.art[id] else { return }
            held = item
            isHeld = true
            model.art.raise(id)
        }, moved: move, ended: drop, tapped: { id in
            guard let item = model.art[id] else { return }
            Haptics.play(.tap)
            if item.text != nil { return write(id) }
            model.art.raise(id)
            if let next = item.next { withOnvoAnimation(OnvoMotion.control) { model.art[id] = next } }
        })
        .accessibilityHidden(true)
    }

    private func move(_ step: StoryItemTouches.Step) {
        guard var item = held else { return }
        item.move(by: step.move)
        item.zoom(by: step.zoom)
        item.angle += step.turn
        held = item
        let settled = item.snapped
        if !settled.guides.subtracting(guides).isEmpty { Haptics.play(.select) }
        guides = settled.guides
        model.art[item.id] = settled.item
        let isOver = hypot(step.finger.x - Self.trash.x, step.finger.y - Self.trash.y) < 46
        guard isOver != isOverTrash else { return }
        isOverTrash = isOver
        if isOver { Haptics.play(.thud) }
    }

    private func drop() {
        if isOverTrash, let held { withOnvoAnimation(OnvoMotion.control) { model.art[held.id] = nil } }
        held = nil
        guides = []
        isOverTrash = false
        isHeld = false
    }

    /// Where the thing in the hand has settled.
    private var lines: some View {
        ZStack {
            if guides.contains(.vertical) { Rectangle().fill(OnvoColor.lemon).frame(width: 1.5) }
            if guides.contains(.horizontal) { Rectangle().fill(OnvoColor.lemon).frame(height: 1.5) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var bin: some View {
        Icon(.trash, filled: isOverTrash, size: 24)
            .frame(width: 54, height: 54)
            .background(isOverTrash ? OnvoColor.danger : .black.opacity(0.5), in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.5) }
            .scaleEffect(isOverTrash ? 1.25 : 1)
            .animation(OnvoMotion.pop, value: isOverTrash)
            .position(x: Self.trash.x * zoom, y: Self.trash.y * zoom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.scale.combined(with: .opacity))
    }
}

/// The canvas for VoiceOver: what is on it, and how to change that without dragging.
private struct StoryCanvasSpeech: ViewModifier {
    let model: StoryComposerModel

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("stories.composer.preview"))
            .accessibilityValue(([model.caption] + model.art.items.compactMap(\.spoken)).filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityAdjustableAction { direction in
                guard model.kind == .photo, !model.fits else { return }
                model.crop.zoom(by: direction == .increment ? 1.25 : 0.8)
            }
            .accessibilityActions {
                if let last = model.art.items.last {
                    Button(tr("stories.editor.removeItem", ["name": last.spoken ?? ""])) { model.art[last.id] = nil }
                }
            }
    }
}

private extension StoryItem {
    @MainActor var spoken: String? {
        switch content {
        case .text(let text): text.words
        case .emoji(let emoji): emoji
        case .badge(_, let words): words
        case .mention(let name, _): "@" + name
        case .clock: tr("stories.editor.time")
        case .photo: tr("stories.composer.photo")
        }
    }
}
