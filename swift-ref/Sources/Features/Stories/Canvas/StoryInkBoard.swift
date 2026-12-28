import SwiftUI
import UIKit

/// What a finger draws with.
struct StoryPen: Equatable {
    var brush = StoryStroke.Brush.pen
    var color: UInt32 = 0xFFFFFF
    var width = 7.0

    static let widths: ClosedRange<Double> = 2...30
}

/// Shows the strokes and, with a pen, takes new ones.
struct StoryInkBoard: UIViewRepresentable {
    let strokes: [StoryStroke]
    /// Nil while nobody draws. Fingers go through then.
    let pen: StoryPen?
    let onStart: () -> Void
    let onStroke: (StoryStroke) -> Void

    func makeUIView(context: Context) -> StoryInkView { StoryInkView() }

    func updateUIView(_ view: StoryInkView, context: Context) {
        view.pen = pen
        view.onStart = onStart
        view.onStroke = onStroke
        view.show(strokes)
    }
}

/// Finished strokes are one picture. The one under the finger is a shape, which the screen
/// draws by itself as fast as the finger moves.
final class StoryInkView: UIView {
    var pen: StoryPen? { didSet { isUserInteractionEnabled = pen != nil } }
    var onStart: () -> Void = {}
    var onStroke: (StoryStroke) -> Void = { _ in }

    private let still = CALayer()
    private let line = CAShapeLayer()
    private let core = CAShapeLayer()
    private var shown: [StoryStroke] = []
    private var picture: UIImage?
    private var live: StoryStroke?
    private var finger: UITouch?
    private var drawnWidth: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        isMultipleTouchEnabled = false
        still.contentsGravity = .resize
        layer.addSublayer(still)
        for shape in [line, core] {
            shape.fillColor = nil
            shape.lineCap = .round
            shape.lineJoin = .round
            layer.addSublayer(shape)
        }
    }

    required init?(coder: NSCoder) { nil }

    private var zoom: CGFloat { bounds.width / StoryArt.canvas.width }
    private var pixels: CGFloat { bounds.width * (window?.screen.scale ?? traitCollection.displayScale) }

    override func layoutSubviews() {
        super.layoutSubviews()
        withoutAnimation {
            still.frame = bounds
            line.frame = bounds
            core.frame = bounds
        }
        if pixels != drawnWidth, pixels > 0 { redraw() }
    }

    func show(_ strokes: [StoryStroke]) {
        guard strokes != shown else { return }
        let isNext = strokes.count == shown.count + 1 && Array(strokes.dropLast()) == shown
        shown = strokes
        guard pixels > 0 else { return }
        if isNext, drawnWidth == pixels, let new = strokes.last {
            set(StoryInk.image(of: [new], over: picture, width: pixels))
        } else {
            redraw()
        }
        if live == nil { clearLine() }
    }

    private func redraw() {
        guard pixels > 0 else { return }
        drawnWidth = pixels
        set(shown.isEmpty ? nil : StoryInk.image(of: shown, width: pixels))
    }

    private func set(_ image: UIImage?) {
        picture = image
        withoutAnimation { still.contents = image?.cgImage }
    }

    // MARK: The finger

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard finger == nil, let pen, let touch = touches.first else { return }
        finger = touch
        live = StoryStroke(brush: pen.brush, color: pen.color, width: pen.width, from: place(of: touch))
        onStart()
        drawLive()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        // The screen notices the finger more often than it shows a new picture.
        for touch in event?.coalescedTouches(for: finger) ?? [finger] { live?.add(place(of: touch)) }
        drawLive()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        live?.add(place(of: finger))
        self.finger = nil
        guard let stroke = live else { return }
        live = nil
        onStroke(stroke)
        // It stays until the picture has it, so nothing blinks.
        if shown.last == stroke { clearLine() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        self.finger = nil
        live = nil
        clearLine()
        withoutAnimation { still.contents = picture?.cgImage }
    }

    private func place(of touch: UITouch) -> CGPoint {
        let point = touch.preciseLocation(in: self)
        return CGPoint(x: point.x / zoom, y: point.y / zoom)
    }

    private func drawLive() {
        guard let live else { return }
        // Only the picture itself can lose something.
        guard live.brush != .eraser else {
            guard picture != nil else { return }
            let image = StoryInk.image(of: [live], over: picture, width: pixels)
            return withoutAnimation { still.contents = image.cgImage }
        }
        var transform = CGAffineTransform(scaleX: zoom, y: zoom)
        let path = StoryInk.path(of: live).copy(using: &transform)
        let color = UIColor(hex: live.color).cgColor
        withoutAnimation {
            line.path = path
            line.strokeColor = color
            line.lineWidth = StoryInk.width(of: live) * zoom
            line.opacity = live.brush == .marker ? 0.5 : 1
            let shines = live.brush == .neon
            line.shadowOpacity = shines ? 1 : 0
            line.shadowColor = color
            line.shadowOffset = .zero
            line.shadowRadius = live.width * 1.1 * zoom
            core.path = shines ? path : nil
            core.strokeColor = UIColor.white.cgColor
            core.lineWidth = StoryInk.core(of: live) * zoom
        }
    }

    private func clearLine() {
        withoutAnimation {
            line.path = nil
            core.path = nil
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
