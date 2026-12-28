import SwiftUI
import UIKit

/// Drawn stickers, kept while they are moved around.
@MainActor
final class StoryItemFaces {
    struct Face { let image: UIImage; let size: CGSize }

    private struct Key: Hashable {
        let content: StoryItem.Content
        /// Pixels for one unit. The canvas can still change its size.
        let sharpness: Int
        let hasPhoto: Bool
    }

    private var faces: [Key: Face] = [:]
    private var sizes: [StoryItem.Content: CGSize] = [:]

    func size(of content: StoryItem.Content) -> CGSize {
        if let size = sizes[content] { return size }
        if sizes.count > 200 { sizes = [:] }
        let size = StoryItemArt.size(of: content)
        sizes[content] = size
        return size
    }

    /// - Parameter pixels: how many the screen has for one unit of the canvas.
    func face(of item: StoryItem, pixels: CGFloat, layers: [String: UIImage]) -> Face {
        var hasPhoto = true
        if case .photo(let layer) = item.content { hasPhoto = layers[layer.file] != nil }
        // A thing that grows is drawn again only now and then.
        let sharpness = max(1, pixels.rounded(.up)) * min(max(item.scale.rounded(.up), 1), 4)
        let key = Key(content: item.content, sharpness: Int(sharpness), hasPhoto: hasPhoto)
        if let face = faces[key] { return face }
        if faces.count > 60 { faces = [:] }
        let image = StoryItemArt { layers[$0] }.image(of: item.content, scale: sharpness)
        let face = Face(image: image, size: size(of: item.content))
        faces[key] = face
        return face
    }
}

/// Everything that lies on the story, where it lies.
struct StoryItemLayer: View {
    let items: [StoryItem]
    let layers: [String: UIImage]
    let faces: StoryItemFaces
    /// How many points one unit of the canvas has.
    let zoom: CGFloat
    /// The one that is written in, or that is about to go.
    var hidden: String?
    var fading: String?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack {
            ForEach(items) { item in
                let face = faces.face(of: item, pixels: zoom * displayScale, layers: layers)
                let bleed = 2 * StoryItemArt.bleed
                Image(uiImage: face.image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: (face.size.width + bleed) * zoom * item.scale, height: (face.size.height + bleed) * zoom * item.scale)
                    .rotationEffect(.radians(item.angle))
                    .scaleEffect(item.id == fading ? 0.35 : 1)
                    .opacity(item.id == hidden ? 0 : item.id == fading ? 0.7 : 1)
                    .position(x: item.center.x * zoom, y: item.center.y * zoom)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(OnvoMotion.control, value: fading)
        // The canvas is measured from the left in every language.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The fingers on things: one moves, two also turn and resize. Where nothing lies, fingers go
/// through to the photo below.
struct StoryItemTouches: UIViewRepresentable {
    struct Step {
        var move = CGSize.zero
        var zoom: CGFloat = 1
        var turn = 0.0
        /// Where the finger is, on the canvas.
        var finger = CGPoint.zero
    }

    let zoom: CGFloat
    let find: (CGPoint) -> String?
    let began: (String) -> Void
    let moved: (Step) -> Void
    let ended: () -> Void
    let tapped: (String) -> Void

    func makeUIView(context: Context) -> StoryTouchView { StoryTouchView() }

    func updateUIView(_ view: StoryTouchView, context: Context) { view.touches = self }
}

final class StoryTouchView: UIView, UIGestureRecognizerDelegate {
    var touches: StoryItemTouches?
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(change))
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(change))
    private lazy var turn = UIRotationGestureRecognizer(target: self, action: #selector(change))
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
    private var fingers = 0
    private var target: String?
    private var isHolding = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        for gesture in [pan, pinch, turn, tap] {
            gesture.delegate = self
            gesture.cancelsTouchesInView = false
            addGestureRecognizer(gesture)
        }
    }

    required init?(coder: NSCoder) { nil }

    /// The second finger belongs to the same thing, wherever it comes down.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if fingers > 0 || isHolding { return self }
        return touches?.find(place(point)) == nil ? nil : self
    }

    override func touchesBegan(_ new: Set<UITouch>, with event: UIEvent?) {
        if fingers == 0, let touch = new.first { target = touches?.find(place(touch.location(in: self))) }
        fingers += new.count
    }

    override func touchesEnded(_ old: Set<UITouch>, with event: UIEvent?) { fingers = max(0, fingers - old.count) }
    override func touchesCancelled(_ old: Set<UITouch>, with event: UIEvent?) { fingers = max(0, fingers - old.count) }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        [pan, pinch, turn].contains(gesture) && [pan, pinch, turn].contains(other)
    }

    private func place(_ point: CGPoint) -> CGPoint {
        let zoom = touches?.zoom ?? 1
        return CGPoint(x: point.x / zoom, y: point.y / zoom)
    }

    @objc private func tapped() {
        if let target { touches?.tapped(target) }
    }

    @objc private func change(_ gesture: UIGestureRecognizer) {
        guard let touches, let target else { return }
        switch gesture.state {
        case .began, .changed:
            if !isHolding {
                isHolding = true
                touches.began(target)
            }
            let move = pan.translation(in: self)
            touches.moved(.init(move: CGSize(width: move.x / touches.zoom, height: move.y / touches.zoom), zoom: pinch.scale,
                                turn: turn.rotation, finger: place(pan.location(in: self))))
            // Every step counts from the last one.
            pan.setTranslation(.zero, in: self)
            pinch.scale = 1
            turn.rotation = 0
        case .ended, .cancelled, .failed:
            let isBusy = [pan, pinch, turn].contains { $0 !== gesture && [.began, .changed].contains($0.state) }
            guard isHolding, !isBusy else { return }
            isHolding = false
            fingers = 0
            touches.ended()
        default: break
        }
    }
}
