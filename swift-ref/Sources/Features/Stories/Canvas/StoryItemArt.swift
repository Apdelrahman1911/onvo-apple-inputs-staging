import UIKit

/// Draws the things that lie on a story, each into a space of its own size that begins at zero.
/// What the editor shows is this drawing, and so is the picture that goes up.
struct StoryItemArt {
    /// The photos on it, by the names of their files.
    let photo: (String) -> UIImage?

    /// Shadows and light reach over the edge.
    static let bleed: CGFloat = 26
    /// The longer side of a photo.
    private static let photoSide: CGFloat = 210

    // MARK: Size

    static func size(of content: StoryItem.Content) -> CGSize {
        switch content {
        case .text(let text): StoryTypesetter(text).size
        case .emoji: CGSize(width: 96, height: 96)
        case .badge(let badge, let words): StoryBadgeArt(badge, words: words).size
        case .mention(let name, _): mention(name, .black).size().padded(18, 11)
        case .clock(let date, let look): clockSize(date, look)
        case .photo(let layer): photoSize(layer)
        }
    }

    private static func photoSize(_ layer: StoryLayer) -> CGSize {
        if layer.shape == .circle { return CGSize(width: photoSide * 0.86, height: photoSide * 0.86) }
        let aspect = max(0.2, min(5, layer.shape == .cutout ? layer.cutoutAspect ?? layer.aspect : layer.aspect))
        return aspect > 1 ? CGSize(width: photoSide, height: photoSide / aspect) : CGSize(width: photoSide * aspect, height: photoSide)
    }

    // MARK: Drawing

    func draw(_ content: StoryItem.Content, in context: CGContext, scale: CGFloat) {
        let size = Self.size(of: content)
        let space = CGRect(origin: .zero, size: size)
        switch content {
        case .text(let text):
            StoryTypesetter(text).draw()
        case .emoji(let emoji):
            let words = NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: 80)])
            words.draw(at: CGPoint(x: (size.width - words.size().width) / 2, y: (size.height - words.size().height) / 2))
        case .badge(let badge, let words):
            StoryBadgeArt(badge, words: words).draw(in: context, scale: scale)
        case .mention(let name, let plate):
            draw(mention: name, plate, in: space, context, scale)
        case .clock(let date, let look):
            draw(clock: date, look, in: space, context, scale)
        case .photo(let layer):
            draw(layer, in: space, context, scale)
        }
    }

    /// The thing with the room around it that its shadow needs.
    func image(of content: StoryItem.Content, scale: CGFloat) -> UIImage {
        let size = Self.size(of: content)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size.padded(Self.bleed, Self.bleed), format: format).image { context in
            context.cgContext.translateBy(x: Self.bleed, y: Self.bleed)
            draw(content, in: context.cgContext, scale: scale)
        }
    }

    /// All of them in their places, on a canvas that is `scale` times as large as its units.
    func draw(_ items: [StoryItem], in context: CGContext, scale: CGFloat) {
        for item in items {
            let size = Self.size(of: item.content)
            context.saveGState()
            context.translateBy(x: item.center.x, y: item.center.y)
            context.rotate(by: item.angle)
            context.scaleBy(x: item.scale, y: item.scale)
            context.translateBy(x: -size.width / 2, y: -size.height / 2)
            draw(item.content, in: context, scale: scale * item.scale)
            context.restoreGState()
        }
    }

    // MARK: A person

    private static func mention(_ name: String, _ color: UIColor) -> NSAttributedString {
        NSAttributedString(string: "@" + name, attributes: [.font: OnvoFont.uiFont(.bold, size: 27), .foregroundColor: color])
    }

    private func draw(mention name: String, _ plate: StoryPlate, in space: CGRect, _ context: CGContext, _ scale: CGFloat) {
        let ink: UIColor = switch plate {
        case .none: UIColor(hex: 0x060705)
        case .solid: UIColor(hex: 0x111609)
        case .glass: .white
        }
        let fill: UIColor = switch plate {
        case .none: .white
        case .solid: UIColor(hex: 0xC1FB55)
        case .glass: UIColor(white: 0.05, alpha: 0.62)
        }
        context.shaded(plate == .glass ? 0 : 0.22, scale) {
            fill.setFill()
            UIBezierPath(roundedRect: space, cornerRadius: 16).fill()
        }
        Self.mention(name, ink).draw(at: CGPoint(x: 18, y: 11))
    }

    // MARK: The time

    /// In the language of the app, also when the device has another one.
    private static func format() -> DateFormatter {
        let format = DateFormatter()
        format.locale = AppLocale.current.format(is24Hour: OnvoFormat.deviceShows24Hours)
        return format
    }

    private static func time(_ date: Date) -> String {
        let format = Self.format()
        format.dateStyle = .none
        format.timeStyle = .short
        return format.string(from: date)
    }

    private static func digits(_ date: Date, _ size: CGFloat, _ color: UIColor = .white) -> NSAttributedString {
        NSAttributedString(string: time(date), attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .black, width: .compressed), .foregroundColor: color, .kern: 0.5,
        ])
    }

    private static func clockSize(_ date: Date, _ look: StoryClock) -> CGSize {
        switch look {
        case .digits: digits(date, 84).size().padded(4, 0)
        case .plate: digits(date, 60).size().padded(22, 8)
        case .day: CGSize(width: 112, height: 122)
        }
    }

    private func draw(clock date: Date, _ look: StoryClock, in space: CGRect, _ context: CGContext, _ scale: CGFloat) {
        switch look {
        case .digits:
            context.shaded(0.4, scale) { Self.digits(date, 84).draw(at: CGPoint(x: 4, y: 0)) }
        case .plate:
            UIColor(hex: 0x060705, alpha: 0.86).setFill()
            UIBezierPath(roundedRect: space, cornerRadius: 22).fill()
            Self.digits(date, 60, UIColor(hex: 0xC1FB55)).draw(at: CGPoint(x: 22, y: 8))
        case .day:
            let format = Self.format()
            let page = UIBezierPath(roundedRect: space, cornerRadius: 24)
            context.shaded(0.25, scale) {
                UIColor.white.setFill()
                page.fill()
            }
            context.saveGState()
            page.addClip()
            UIColor(hex: 0xFF4B4B).setFill()
            context.fill(CGRect(x: 0, y: 0, width: space.width, height: 36))
            context.restoreGState()
            func line(_ template: String, _ font: UIFont, _ color: UIColor, middle: CGFloat) {
                format.setLocalizedDateFormatFromTemplate(template)
                let words = NSAttributedString(string: format.string(from: date).uppercased(), attributes: [.font: font, .foregroundColor: color])
                words.draw(at: CGPoint(x: (space.width - words.size().width) / 2, y: middle - words.size().height / 2))
            }
            line("MMM", .systemFont(ofSize: 19, weight: .heavy), .white, middle: 18)
            line("d", .systemFont(ofSize: 62, weight: .bold, width: .condensed), UIColor(hex: 0x060705), middle: 80)
        }
    }

    // MARK: A photo

    private func draw(_ layer: StoryLayer, in space: CGRect, _ context: CGContext, _ scale: CGFloat) {
        guard let image = photo(layer.shape == .cutout ? layer.cutout ?? layer.file : layer.file) else {
            UIColor(white: 1, alpha: 0.2).setFill()
            return UIBezierPath(roundedRect: space, cornerRadius: 18).fill()
        }
        guard layer.shape != .cutout else { return context.shaded(0.28, scale) { image.draw(in: space) } }
        let radius = layer.shape == .circle ? space.width / 2 : 20
        context.shaded(0.3, scale) {
            UIColor.white.setFill()
            UIBezierPath(roundedRect: space, cornerRadius: radius).fill()
        }
        let inner = space.insetBy(dx: 5, dy: 5)
        context.saveGState()
        UIBezierPath(roundedRect: inner, cornerRadius: radius - 5).addClip()
        let fill = max(inner.width / image.size.width, inner.height / image.size.height)
        let whole = CGSize(width: image.size.width * fill, height: image.size.height * fill)
        image.draw(in: CGRect(x: inner.midX - whole.width / 2, y: inner.midY - whole.height / 2, width: whole.width, height: whole.height))
        context.restoreGState()
    }
}

extension CGSize {
    /// Larger by this much on each side.
    func padded(_ across: CGFloat, _ down: CGFloat) -> CGSize { CGSize(width: ceil(width) + 2 * across, height: ceil(height) + 2 * down) }
}

extension CGContext {
    /// Draws all of it as one thing with one soft shadow. Shadows do not grow with the canvas by themselves.
    func shaded(_ strength: CGFloat, _ scale: CGFloat, _ content: () -> Void) {
        saveGState()
        if strength > 0 {
            setShadow(offset: CGSize(width: 0, height: 3 * scale), blur: 12 * scale, color: UIColor.black.withAlphaComponent(strength).cgColor)
        }
        beginTransparencyLayer(auxiliaryInfo: nil)
        content()
        endTransparencyLayer()
        restoreGState()
    }
}
