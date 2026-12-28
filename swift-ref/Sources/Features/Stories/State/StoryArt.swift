#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// What somebody made on a story: a look, strokes, and things that can be moved.
///
/// Every place and size is measured on a canvas that is 390 wide, whatever the phone. So a story
/// looks the same in the editor, in the picture that goes up, and when the draft comes back.
struct StoryArt: Codable, Equatable, Sendable {
    static let canvas = CGSize(width: 390, height: 390.0 * 16 / 9)
    /// More would only make the picture slow to draw.
    static let mostItems = 40

    var look = StoryLook.none
    var strokes: [StoryStroke] = []
    /// From the back to the front.
    var items: [StoryItem] = []

    var isEmpty: Bool { look == .none && strokes.isEmpty && items.isEmpty }
    var hasRoom: Bool { items.count < Self.mostItems }

    /// The files of the photos that lie on it.
    var photos: Set<String> {
        items.reduce(into: []) { files, item in
            guard case .photo(let layer) = item.content else { return }
            files.formUnion([layer.file, layer.cutout].compactMap { $0 })
        }
    }

    /// The same art has the same edition, so a picture that went up once is not drawn again.
    var edition: String {
        guard !isEmpty else { return "plain" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let bytes = (try? encoder.encode(self)) ?? Data()
        // FNV-1a. It only has to tell apart what one person makes in one sitting.
        let sum = bytes.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        return String(sum, radix: 36)
    }

    // MARK: Items

    func index(of id: String) -> Int? { items.firstIndex { $0.id == id } }

    subscript(id: String) -> StoryItem? {
        get { items.first { $0.id == id } }
        set {
            guard let index = index(of: id) else { return }
            if let newValue { items[index] = newValue } else { items.remove(at: index) }
        }
    }

    /// Whatever is touched comes to the front.
    mutating func raise(_ id: String) {
        guard let index = index(of: id), index != items.count - 1 else { return }
        items.append(items.remove(at: index))
    }

    /// Where something new covers the least: the middle, or the nearest height without anything.
    var freePlace: CGPoint {
        let heights: [CGFloat] = [0.44, 0.58, 0.3, 0.7, 0.2]
        let gap = { (height: CGFloat) in items.map { abs($0.center.y / Self.canvas.height - height) }.min() ?? 1 }
        let best = heights.first { gap($0) > 0.11 } ?? heights.max { gap($0) < gap($1) } ?? 0.5
        return CGPoint(x: Self.canvas.width / 2, y: Self.canvas.height * best)
    }

    /// The thing at the front that lies under a finger.
    /// - Parameter size: how large a thing is before it is scaled.
    func item(at point: CGPoint, size: (StoryItem) -> CGSize) -> StoryItem? {
        items.last { $0.covers(point, size: size($0)) }
    }
}

/// How the picture behind everything is colored.
enum StoryLook: String, Codable, Sendable, CaseIterable, Identifiable {
    case none, vivid, golden, frost, film, dream, mono, noir, pixel

    var id: Self { self }
}

// MARK: - Drawing

/// One line of a finger.
struct StoryStroke: Codable, Equatable, Sendable {
    enum Brush: String, Codable, Sendable, CaseIterable, Identifiable {
        case pen, marker, neon, arrow, eraser

        var id: Self { self }
    }

    var brush: Brush
    var color: UInt32
    var width: Double
    private(set) var points: [CGPoint]

    init(brush: Brush, color: UInt32, width: Double, from point: CGPoint) {
        self.brush = brush
        self.color = color
        self.width = width
        points = [Self.rounded(point)]
    }

    /// Points that lie closer together than anybody can see are left out.
    mutating func add(_ point: CGPoint) {
        let point = Self.rounded(point)
        guard let last = points.last, hypot(point.x - last.x, point.y - last.y) >= 1.2 else { return }
        points.append(point)
    }

    /// The two ends of the head of an arrow. Nil while the line is too short to have a direction.
    var head: (left: CGPoint, tip: CGPoint, right: CGPoint)? {
        guard brush == .arrow, let tip = points.last else { return nil }
        // A finger trembles at the end, so the direction comes from a little further back.
        guard let back = points.last(where: { hypot($0.x - tip.x, $0.y - tip.y) >= 14 }) else { return nil }
        let direction = atan2(tip.y - back.y, tip.x - back.x)
        let length = 12 + width * 2.4
        func end(_ turn: Double) -> CGPoint {
            CGPoint(x: tip.x - length * cos(direction + turn), y: tip.y - length * sin(direction + turn))
        }
        return (end(0.6), tip, end(-0.6))
    }

    private static func rounded(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x * 10).rounded() / 10, y: (point.y * 10).rounded() / 10)
    }
}

// MARK: - Things

/// Something that lies on a story and can be moved, turned and made larger.
struct StoryItem: Codable, Equatable, Sendable, Identifiable {
    enum Content: Codable, Hashable, Sendable {
        case text(StoryText)
        case emoji(String)
        case badge(StoryBadge, words: String)
        case mention(String, StoryPlate)
        case clock(Date, StoryClock)
        case photo(StoryLayer)
    }

    static let scales: ClosedRange<CGFloat> = 0.25...8

    let id: String
    var content: Content
    var center: CGPoint
    var scale: CGFloat
    /// Clockwise, in radians.
    var angle: Double

    init(id: String = UUID().uuidString, _ content: Content, at center: CGPoint? = nil, scale: CGFloat = 1, angle: Double = 0) {
        self.id = id
        self.content = content
        self.center = center ?? CGPoint(x: StoryArt.canvas.width / 2, y: StoryArt.canvas.height * 0.44)
        self.scale = scale
        self.angle = angle
    }

    var text: StoryText? { if case .text(let text) = content { text } else { nil } }

    // MARK: Fingers

    /// Small things are easier to catch than they look.
    func covers(_ point: CGPoint, size: CGSize) -> Bool {
        let dx = point.x - center.x, dy = point.y - center.y
        let across = dx * cos(-angle) - dy * sin(-angle), down = dx * sin(-angle) + dy * cos(-angle)
        return abs(across) <= max(size.width * scale / 2 + 8, 24) && abs(down) <= max(size.height * scale / 2 + 8, 24)
    }

    mutating func move(by step: CGSize) {
        // Its middle stays on the canvas, so nothing can get lost outside.
        center = CGPoint(x: min(max(center.x + step.width, 0), StoryArt.canvas.width),
                         y: min(max(center.y + step.height, 0), StoryArt.canvas.height))
    }

    mutating func zoom(by factor: CGFloat) {
        guard factor.isFinite, factor > 0 else { return }
        scale = min(max(scale * factor, Self.scales.lowerBound), Self.scales.upperBound)
    }

    /// Settles in the middle and upright when it is nearly there.
    var snapped: (item: StoryItem, guides: StoryGuides) {
        var item = self
        var guides = StoryGuides()
        if abs(center.x - StoryArt.canvas.width / 2) < 6 {
            item.center.x = StoryArt.canvas.width / 2
            guides.insert(.vertical)
        }
        if abs(center.y - StoryArt.canvas.height / 2) < 6 {
            item.center.y = StoryArt.canvas.height / 2
            guides.insert(.horizontal)
        }
        let quarter = Double.pi / 2
        let nearest = (angle / quarter).rounded() * quarter
        if abs(angle - nearest) < 0.06 {
            item.angle = nearest
            guides.insert(.upright)
        }
        return (item, guides)
    }

    /// A tap gives most things another face. Words open for writing instead.
    var next: StoryItem? {
        var item = self
        switch content {
        case .text, .emoji: return nil
        case .badge(let badge, let words): item.content = .badge(badge, words: words)
        case .mention(let name, let plate): item.content = .mention(name, plate.next)
        case .clock(let date, let look): item.content = .clock(date, look.next)
        case .photo(let layer): item.content = .photo(layer.next)
        }
        return item == self ? nil : item
    }
}

/// What a thing has settled on while it is moved.
struct StoryGuides: OptionSet, Sendable {
    let rawValue: Int

    static let vertical = StoryGuides(rawValue: 1)
    static let horizontal = StoryGuides(rawValue: 2)
    static let upright = StoryGuides(rawValue: 4)
}

/// Words on the picture.
struct StoryText: Codable, Hashable, Sendable {
    enum Face: String, Codable, Sendable, CaseIterable, Identifiable {
        case modern, poster, round, classic, typewriter, hand, neon

        var id: Self { self }
    }

    enum Side: String, Codable, Sendable, CaseIterable { case center, leading, trailing }

    static let sizes: ClosedRange<Double> = 16...72
    static let longest = 300

    var words = ""
    var face = Face.modern
    var color: UInt32 = 0xFFFFFF
    var plate = StoryPlate.none
    var side = Side.center
    var size = 34.0

    var isEmpty: Bool { words.allSatisfy(\.isWhitespace) }
}

/// What lies behind words.
enum StoryPlate: String, Codable, Sendable, CaseIterable {
    case none, solid, glass
}

enum StoryClock: String, Codable, Sendable, CaseIterable {
    case digits, plate, day
}

/// A photo on top of the story.
struct StoryLayer: Codable, Hashable, Sendable {
    enum Shape: String, Codable, Sendable, CaseIterable { case rounded, circle, cutout }

    let file: String
    /// Only what stands in front of the background. Nil when nothing was found.
    var cutout: String?
    /// Width by height.
    let aspect: Double
    var cutoutAspect: Double?
    var shape = Shape.rounded

    var next: StoryLayer {
        var layer = self
        layer.shape = shape.next
        if layer.shape == .cutout, cutout == nil { layer.shape = layer.shape.next }
        return layer
    }
}

/// Ready-made words that people who play say all the time.
enum StoryBadge: String, Codable, Sendable, CaseIterable, Identifiable {
    case letsPlay, highScore, myGame, gg, glhf, newGame, win, wip, soon, afk

    var id: Self { self }
}

extension CaseIterable where Self: Equatable {
    /// The one after this, and the first after the last.
    var next: Self {
        let all = Array(Self.allCases)
        guard let index = all.firstIndex(of: self) else { return self }
        return all[(index + 1) % all.count]
    }
}

/// Black or white, whichever can be read on a color.
enum StoryInkColor {
    static let palette: [UInt32] = [
        0xFFFFFF, 0x060705, 0xC1FB55, 0x35E0A1, 0x33C3FF, 0x4B6BFF, 0x9B5CFF, 0xFF4FA3, 0xFF4B4B, 0xFF9A2E, 0xFFDD3C, 0xB9825A,
    ]

    static func isLight(_ hex: UInt32) -> Bool {
        let red = Double(hex >> 16 & 0xFF), green = Double(hex >> 8 & 0xFF), blue = Double(hex & 0xFF)
        return (red * 0.299 + green * 0.587 + blue * 0.114) / 255 > 0.62
    }

    static func onTop(of hex: UInt32) -> UInt32 { isLight(hex) ? 0x060705 : 0xFFFFFF }
}
