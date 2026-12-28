import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

// What the drawn looks are made of. Everything is a shape or a small picture, because the export knows no blur and no shader.

extension Color {
    static func card(_ hex: UInt32, _ alpha: Double = 1) -> Color { Color(hex: hex, alpha: alpha) }
}

/// The sign of ONVO, as on the icon of the app.
struct CardMark: View {
    let color: Color
    let width: CGFloat

    var body: some View {
        Image("OnvoMark").renderingMode(.template).resizable().scaledToFit().frame(width: width).foregroundStyle(color)
            .environment(\.layoutDirection, .leftToRight)
    }
}

/// Fine grain, like film. It also hides the steps of a long gradient.
struct CardGrain: View {
    var strength = 0.16

    private static let picture: UIImage? = {
        let gray = CIFilter.colorControls()
        gray.inputImage = CIFilter.randomGenerator().outputImage
        gray.saturation = 0
        guard let output = gray.outputImage, let image = CIContext().createCGImage(output, from: CGRect(x: 0, y: 0, width: 540, height: 960)) else { return nil }
        return UIImage(cgImage: image)
    }()

    var body: some View {
        if let picture = Self.picture { CardFill(picture: picture).blendMode(.overlay).opacity(strength) }
    }
}

/// Dots in rows, as large as the closure says for a place between 0 and 1.
struct CardDots: View {
    let color: Color
    var step: CGFloat = 12
    let size: (CGPoint) -> CGFloat

    var body: some View {
        Canvas { canvas, area in
            var path = Path(), row = 0
            for y in stride(from: 0, through: area.height + step, by: step * 0.86) {
                for x in stride(from: row.isMultiple(of: 2) ? 0 : step / 2, through: area.width + step, by: step) {
                    let radius = size(CGPoint(x: x / area.width, y: y / area.height)) * step * 0.6
                    if radius > 0.3 { path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)) }
                }
                row += 1
            }
            canvas.fill(path, with: .color(color))
        }
    }
}

/// The lines of an old screen.
struct CardScanlines: View {
    var color = Color.black.opacity(0.34)
    var step: CGFloat = 3.4

    var body: some View {
        Canvas { canvas, area in
            var path = Path()
            for y in stride(from: 0, through: area.height, by: step) { path.addRect(CGRect(x: 0, y: y, width: area.width, height: step * 0.42)) }
            canvas.fill(path, with: .color(color))
        }
    }
}

/// Bars that belong to an address: the same one always gives the same bars.
struct CardBarcode: View {
    let text: String
    let color: Color

    var body: some View {
        Canvas { canvas, area in
            var seed = CardSeed(text), x: CGFloat = 0, path = Path()
            while x < area.width {
                let bar = CGFloat(seed.next(4) + 1), space = CGFloat(seed.next(3) + 1)
                path.addRect(CGRect(x: x, y: 0, width: min(bar, area.width - x), height: area.height))
                x += bar + space
            }
            canvas.fill(path, with: .color(color))
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Numbers out of a text that are the same on every phone and every day.
struct CardSeed {
    private var state: UInt64 = 0xcbf2_9ce4_8422_2325

    init(_ text: String) { for byte in text.utf8 { state = (state ^ UInt64(byte)) &* 0x100_0000_01b3 } }

    mutating func next(_ limit: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(max(limit, 1)))
    }
}

/// A burst with points, for a shout.
struct CardBurst: Shape {
    var points = 14
    var depth: CGFloat = 0.8

    func path(in rect: CGRect) -> Path {
        Path { path in
            for step in 0..<(points * 2) {
                let share: CGFloat = step.isMultiple(of: 2) ? 1 : depth, angle = CGFloat(step) / CGFloat(points) * .pi - .pi / 2
                let point = CGPoint(x: rect.midX + cos(angle) * rect.width / 2 * share, y: rect.midY + sin(angle) * rect.height / 2 * share)
                step == 0 ? path.move(to: point) : path.addLine(to: point)
            }
            path.closeSubpath()
        }
    }
}

extension ShareCardData {
    /// The face of whoever speaks. A question comes from somebody without a name.
    var speaker: UIImage? { kind == .question ? guestAvatar : avatar }
    @MainActor var speakerName: String { kind == .question ? tr("guest.name") : name }
    /// A person is the picture, a game has its cover, and a post may have a photo.
    var scene: UIImage? { kind == .question ? nil : isGame || kind == .post ? art : art ?? avatar }

    /// The kind of thing, in one word.
    @MainActor var label: String {
        switch kind {
        case .room: tr("share.pass.room")
        case .invite: tr("share.pass.invite")
        case .game: tr("share.pass.game")
        case .messageLink, .question: tr("share.pass.message")
        case .profile: tr("share.pass.player")
        case .post, .story: "ONVO"
        }
    }
}

/// Glows like a tube of gas.
struct CardGlow: ViewModifier {
    let color: Color
    var size: CGFloat = 1

    func body(content: Content) -> some View {
        content.shadow(color: color, radius: 2 * size).shadow(color: color.opacity(0.8), radius: 9 * size).shadow(color: color.opacity(0.5), radius: 26 * size)
    }
}
