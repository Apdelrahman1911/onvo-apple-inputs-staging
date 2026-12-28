import UIKit

/// How words look on a story. The field they are written in and the finished picture share it,
/// so nothing jumps when the keyboard goes away.
enum StoryType {
    /// Lines break here, on every phone.
    static let width: CGFloat = 334
    /// Room for the plate around the words.
    static let margin = CGSize(width: 14, height: 8)

    static func font(_ face: StoryText.Face, size: CGFloat) -> UIFont {
        switch face {
        case .modern: OnvoFont.uiFont(.bold, size: size)
        case .poster: .systemFont(ofSize: size * 1.25, weight: .black, width: .compressed)
        case .round: designed(.rounded, .heavy, size)
        case .classic: designed(.serif, .bold, size)
        case .typewriter: designed(.monospaced, .semibold, size * 0.88)
        case .hand: UIFont(name: "BradleyHandITCTT-Bold", size: size * 1.12) ?? designed(.rounded, .bold, size)
        case .neon: designed(.rounded, .semibold, size)
        }
    }

    private static func designed(_ design: UIFontDescriptor.SystemDesign, _ weight: UIFont.Weight, _ size: CGFloat) -> UIFont {
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        return system.fontDescriptor.withDesign(design).map { UIFont(descriptor: $0, size: size) } ?? system
    }

    /// - Parameter zoom: how many points one unit of the canvas has.
    static func attributes(of text: StoryText, zoom: CGFloat = 1) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        let isRightToLeft = TextDirection.isRTL(text.words)
        paragraph.alignment = switch text.side {
        case .center: .center
        case .leading: isRightToLeft ? .right : .left
        case .trailing: isRightToLeft ? .left : .right
        }
        paragraph.baseWritingDirection = isRightToLeft ? .rightToLeft : .leftToRight
        return [.font: font(text.face, size: text.size * zoom), .paragraphStyle: paragraph, .foregroundColor: UIColor(hex: ink(of: text))]
    }

    /// The words take the color. On a plate the plate does, and the words stand out from it.
    static func ink(of text: StoryText) -> UInt32 {
        if text.plate == .solid { return StoryInkColor.onTop(of: text.color) }
        return text.face == .neon ? 0xFFFFFF : text.color
    }

    static func plate(of text: StoryText) -> UIColor? {
        switch text.plate {
        case .none: nil
        case .solid: UIColor(hex: text.color)
        case .glass: UIColor(white: StoryInkColor.isLight(text.color) ? 0.02 : 1, alpha: 0.55)
        }
    }

    /// Light or shadow around the letters.
    struct Halo { let color: UIColor; let blur: CGFloat; let layers: Int }

    static func halo(of text: StoryText, zoom: CGFloat = 1) -> Halo? {
        if text.face == .neon {
            // One layer alone is too weak to shine.
            return Halo(color: UIColor(hex: text.plate == .solid ? ink(of: text) : text.color), blur: text.size * 0.36 * zoom, layers: 3)
        }
        guard text.plate == .none, StoryInkColor.isLight(text.color) else { return nil }
        return Halo(color: .black.withAlphaComponent(0.35), blur: 5 * zoom, layers: 1)
    }
}

/// Lays out words and draws the plate behind them, which follows the length of every line.
final class StoryTypesetter {
    let storage = NSTextStorage()
    let layout = StoryPlateLayout()
    let container: NSTextContainer

    init(width: CGFloat) {
        container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
    }

    convenience init(_ text: StoryText) {
        self.init(width: StoryType.width)
        storage.setAttributedString(NSAttributedString(string: text.words, attributes: StoryType.attributes(of: text)))
        layout.plate = StoryType.plate(of: text)
        layout.halo = StoryType.halo(of: text)
        layout.ensureLayout(for: container)
    }

    /// Where the words are inside of the container, without the empty room next to short lines.
    private var used: CGRect {
        let lines = layout.lines(in: container)
        return lines.dropFirst().reduce(lines.first ?? .zero) { $0.union($1) }
    }

    /// With the plate around it.
    var size: CGSize {
        let used = used
        return CGSize(width: ceil(used.width) + 2 * StoryType.margin.width, height: ceil(used.height) + 2 * StoryType.margin.height)
    }

    /// Into a space of `size` that begins at zero.
    func draw() {
        let used = used
        let origin = CGPoint(x: StoryType.margin.width - used.minX, y: StoryType.margin.height - used.minY)
        let glyphs = layout.glyphRange(for: container)
        layout.drawBackground(forGlyphRange: glyphs, at: origin)
        layout.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }
}

final class StoryPlateLayout: NSLayoutManager {
    /// Nil is no plate.
    var plate: UIColor?
    var halo: StoryType.Halo?
    var zoom: CGFloat = 1

    /// The words of every line, without the room at its ends.
    func lines(in container: NSTextContainer) -> [CGRect] {
        var lines: [CGRect] = []
        enumerateLineFragments(forGlyphRange: glyphRange(for: container)) { _, used, _, glyphs, _ in
            let words = (self.textStorage?.string as NSString?)?.substring(with: self.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
            // An empty line only takes up height.
            let isEmpty = words?.allSatisfy(\.isWhitespace) != false
            lines.append(isEmpty ? CGRect(x: used.midX, y: used.minY, width: 0, height: used.height) : used)
        }
        return lines
    }

    override func drawGlyphs(forGlyphRange glyphs: NSRange, at origin: CGPoint) {
        if let halo, let context = UIGraphicsGetCurrentContext() {
            context.saveGState()
            // A blur is measured in pixels, whatever the drawing is scaled by.
            context.setShadow(offset: .zero, blur: halo.blur * hypot(context.ctm.a, context.ctm.b), color: halo.color.cgColor)
            for _ in 0..<halo.layers { super.drawGlyphs(forGlyphRange: glyphs, at: origin) }
            context.restoreGState()
        }
        super.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }

    override func drawBackground(forGlyphRange glyphs: NSRange, at origin: CGPoint) {
        super.drawBackground(forGlyphRange: glyphs, at: origin)
        guard let plate, let container = textContainers.first, let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        context.translateBy(x: origin.x, y: origin.y)
        context.setFillColor(plate.cgColor)
        for block in lines(in: container).split(whereSeparator: { $0.width == 0 }) {
            context.addPath(StoryPlateShape.path(around: Array(block), margin: StoryType.margin.scaled(zoom), radius: 10 * zoom))
            context.fillPath()
        }
        context.restoreGState()
    }
}

private extension CGSize {
    func scaled(_ factor: CGFloat) -> CGSize { CGSize(width: width * factor, height: height * factor) }
}

/// One shape around lines of different lengths, round on the outside and on the inside.
enum StoryPlateShape {
    static func path(around lines: [CGRect], margin: CGSize, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        guard !lines.isEmpty else { return path }
        var rows = lines.map { $0.insetBy(dx: -margin.width, dy: 0) }
        rows[0].origin.y -= margin.height
        rows[0].size.height += margin.height
        rows[rows.count - 1].size.height += margin.height

        // Steps that are too small for two round corners look like a mistake, so they go.
        for _ in rows {
            for index in rows.indices.dropLast() {
                let (above, below) = (rows[index], rows[index + 1])
                if abs(above.minX - below.minX) < 2 * radius {
                    let left = min(above.minX, below.minX)
                    rows[index] = CGRect(x: left, y: above.minY, width: above.maxX - left, height: above.height)
                    rows[index + 1] = CGRect(x: left, y: below.minY, width: below.maxX - left, height: below.height)
                }
                if abs(above.maxX - below.maxX) < 2 * radius {
                    let right = max(above.maxX, below.maxX)
                    rows[index].size.width = right - rows[index].minX
                    rows[index + 1].size.width = right - rows[index + 1].minX
                }
            }
        }

        var corners: [CGPoint] = []
        func add(_ x: CGFloat, _ y: CGFloat) {
            let point = CGPoint(x: x, y: y)
            guard corners.last != point else { return }
            // Three on one line are two.
            if corners.count > 1, corners[corners.count - 1].x == x, corners[corners.count - 2].x == x { corners.removeLast() }
            corners.append(point)
        }
        for (index, row) in rows.enumerated() {
            add(row.maxX, row.minY)
            add(row.maxX, index + 1 < rows.count ? rows[index + 1].minY : row.maxY)
        }
        for (index, row) in rows.enumerated().reversed() {
            add(row.minX, index + 1 < rows.count ? rows[index + 1].minY : row.maxY)
            add(row.minX, row.minY)
        }
        guard corners.count > 3 else { return path }
        path.move(to: CGPoint(x: (corners[corners.count - 1].x + corners[0].x) / 2, y: corners[0].y))
        for (index, corner) in corners.enumerated() {
            let next = corners[(index + 1) % corners.count], last = corners[(index + corners.count - 1) % corners.count]
            let room = min(hypot(next.x - corner.x, next.y - corner.y), hypot(last.x - corner.x, last.y - corner.y)) / 2
            path.addArc(tangent1End: corner, tangent2End: next, radius: min(radius, room))
        }
        path.closeSubpath()
        return path
    }
}
