import CoreText
import UIKit

/// Ready-made words, cut out like a real sticker: thick white edge, deep letters, a color of their own.
struct StoryBadgeArt {
    private let path: CGPath
    private let colors: (UInt32, UInt32)
    private let tilt: CGFloat
    private static let edge: CGFloat = 9
    private static let depth: CGFloat = 4

    init(_ badge: StoryBadge, words: String) {
        let letters = Self.letters(words)
        tilt = badge.tilt
        colors = badge.colors
        var turn = CGAffineTransform(rotationAngle: badge.tilt)
        let turned = letters.copy(using: &turn) ?? letters
        let box = turned.boundingBoxOfPath
        var home = CGAffineTransform(translationX: Self.edge - box.minX, y: Self.edge - box.minY)
        path = turned.copy(using: &home) ?? turned
    }

    var size: CGSize {
        let box = path.boundingBoxOfPath
        return CGSize(width: ceil(box.width) + 2 * Self.edge, height: ceil(box.height) + 2 * Self.edge + Self.depth)
    }

    func draw(in context: CGContext, scale: CGFloat) {
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.shaded(0.3, scale) {
            // The white edge goes around the depth, too.
            context.setFillColor(UIColor.white.cgColor)
            context.setStrokeColor(UIColor.white.cgColor)
            context.setLineWidth(2 * Self.edge)
            for step in [CGFloat(0), Self.depth] { fill(context, down: step, stroked: true) }
        }
        context.setFillColor(UIColor(hex: 0x060705).cgColor)
        context.setStrokeColor(UIColor(hex: 0x060705).cgColor)
        context.setLineWidth(3)
        for step in stride(from: Self.depth, through: 0, by: -1) { fill(context, down: step, stroked: true) }

        context.saveGState()
        context.addPath(path)
        context.clip()
        let box = path.boundingBoxOfPath
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        let shades = [colors.0, colors.1].map { UIColor(hex: $0).cgColor } as CFArray
        if let gradient = CGGradient(colorsSpace: space, colors: shades, locations: [0.1, 0.9]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: box.midX, y: box.minY), end: CGPoint(x: box.midX, y: box.maxY),
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        context.restoreGState()
    }

    private func fill(_ context: CGContext, down: CGFloat, stroked: Bool) {
        context.saveGState()
        context.translateBy(x: 0, y: down)
        context.addPath(path)
        context.drawPath(using: stroked ? .fillStroke : .fill)
        context.restoreGState()
    }

    /// The outlines of the words, shaped by the system, so that Arabic letters join.
    private static func letters(_ words: String) -> CGPath {
        let font = UIFont.systemFont(ofSize: 58, weight: .black, width: .condensed)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: words, attributes: [.font: font]))
        let path = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run)
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard count > 0, let value = attributes[kCTFontAttributeName as String] else { continue }
            let runFont = value as! CTFont
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &places)
            for (glyph, place) in zip(glyphs, places) {
                // Letters grow upwards, pictures downwards.
                var turn = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: place.x, ty: -place.y)
                if let outline = CTFontCreatePathForGlyph(runFont, glyph, &turn) { path.addPath(outline) }
            }
        }
        return path
    }
}

extension StoryBadge {
    /// From the top of the letters to their foot.
    var colors: (UInt32, UInt32) {
        switch self {
        case .letsPlay: (0xE4FF9A, 0x9BE021)
        case .highScore: (0xFFE066, 0xFF8A1F)
        case .myGame: (0x8BE3FF, 0x2F8CFF)
        case .gg: (0xFF9AD0, 0xFF2E86)
        case .glhf: (0xC7A6FF, 0x7A3BFF)
        case .newGame: (0x9BFFD6, 0x14C98B)
        case .win: (0xFFF3A0, 0xFFC21A)
        case .wip: (0xFFC38A, 0xFF6A1A)
        case .soon: (0xB8C7FF, 0x4B6BFF)
        case .afk: (0xF1F3EE, 0xA9B09F)
        }
    }

    fileprivate var tilt: CGFloat {
        switch self {
        case .letsPlay, .gg, .win: -0.1
        case .highScore, .wip: 0.06
        case .glhf, .afk: -0.05
        case .myGame, .newGame, .soon: 0.04
        }
    }

    /// In the language of the app. A story keeps the words it was made with.
    @MainActor var words: String { tr("stories.badge." + rawValue) }
}
