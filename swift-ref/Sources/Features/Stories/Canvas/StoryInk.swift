import UIKit

/// Draws the strokes of a story. The editor and the picture that goes up both come through here.
enum StoryInk {
    /// - Parameter scale: how many pixels one unit of the canvas has. Only a glow needs to know.
    static func draw(_ strokes: [StoryStroke], in context: CGContext, scale: CGFloat) {
        strokes.forEach { draw($0, in: context, scale: scale) }
    }

    static func draw(_ stroke: StoryStroke, in context: CGContext, scale: CGFloat) {
        let color = UIColor(hex: stroke.color).cgColor
        context.saveGState()
        defer { context.restoreGState() }
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setLineWidth(width(of: stroke))
        context.setStrokeColor(color)
        context.addPath(path(of: stroke))
        switch stroke.brush {
        case .pen, .arrow:
            context.strokePath()
        case .marker:
            context.setAlpha(0.5)
            context.strokePath()
        case .eraser:
            context.setBlendMode(.clear)
            context.strokePath()
        case .neon:
            // Twice, because one shadow alone is too weak to shine.
            for _ in 0..<2 {
                context.setShadow(offset: .zero, blur: stroke.width * 1.7 * scale, color: color)
                context.addPath(path(of: stroke))
                context.strokePath()
            }
            context.setShadow(offset: .zero, blur: 0, color: nil)
            context.setStrokeColor(UIColor.white.cgColor)
            context.setLineWidth(core(of: stroke))
            context.addPath(path(of: stroke))
            context.strokePath()
        }
    }

    static func width(of stroke: StoryStroke) -> CGFloat {
        switch stroke.brush {
        case .pen, .arrow: stroke.width
        case .marker: stroke.width * 2.2
        case .neon: stroke.width * 0.9
        case .eraser: stroke.width * 2.4
        }
    }

    /// The bright middle of a neon line.
    static func core(of stroke: StoryStroke) -> CGFloat { stroke.width * 0.5 }

    /// Bends through the middle between every two points, so that no corner of the finger is left.
    static func path(of stroke: StoryStroke) -> CGPath {
        let path = CGMutablePath()
        let points = stroke.points
        guard let first = points.first, let last = points.last else { return path }
        path.move(to: first)
        if points.count < 3 {
            path.addLine(to: last)
        } else {
            for index in 1..<points.count - 1 {
                let (point, next) = (points[index], points[index + 1])
                path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
            }
            path.addLine(to: last)
        }
        if let head = stroke.head {
            path.move(to: head.left)
            path.addLine(to: head.tip)
            path.addLine(to: head.right)
        }
        return path
    }

    /// Strokes on nothing, `width` pixels wide.
    static func image(of strokes: [StoryStroke], over old: UIImage? = nil, width: CGFloat) -> UIImage {
        let scale = width / StoryArt.canvas.width
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: StoryArt.canvas, format: format).image { context in
            old?.draw(in: CGRect(origin: .zero, size: StoryArt.canvas))
            draw(strokes, in: context.cgContext, scale: scale)
        }
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// Without its transparency, for colors from the system's picker.
    var hex: UInt32 {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        guard getRed(&red, green: &green, blue: &blue, alpha: nil) else { return 0xFFFFFF }
        func part(_ value: CGFloat) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
        return part(red) << 16 | part(green) << 8 | part(blue)
    }
}
