import SwiftUI

/// Soft light in the colors of ONVO that moves slowly, like the melted colors of a picture, but without one.
struct LivingShade: View {
    enum Tone {
        /// The colors of the page with a little green.
        case calm
        /// The poster of the sign-in, pale lemon. It is only used on light.
        case poster
    }

    var tone = Tone.calm
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    private struct Light {
        let color: Color
        let strength: Double
        /// Of the width of the view.
        let size: Double
        let place: UnitPoint
        let way: CGSize
        let speed: Double
    }

    private var ground: Color { tone == .poster ? Color(hex: 0xE4F5C4) : scheme == .dark ? Color(hex: 0x080B05) : Color(hex: 0xF4FBE6) }

    private var lights: [Light] {
        tone == .poster ? [
            Light(color: Color(hex: 0xF8FFE9), strength: 0.95, size: 1.5, place: UnitPoint(x: 0.1, y: 0.05), way: CGSize(width: 0.14, height: 0.1), speed: 0.21),
            Light(color: Color(hex: 0xCDEB95), strength: 0.8, size: 1.7, place: UnitPoint(x: 1, y: 0.95), way: CGSize(width: 0.14, height: 0.1), speed: 0.17),
            Light(color: Color(hex: 0xDDF7D2), strength: 0.8, size: 1.1, place: UnitPoint(x: 0.75, y: 0.2), way: CGSize(width: 0.2, height: 0.1), speed: 0.26),
        ] : scheme == .dark ? [
            Light(color: Color(hex: 0x2F5A12), strength: 0.75, size: 1.8, place: UnitPoint(x: 0.12, y: 0.02), way: CGSize(width: 0.14, height: 0.08), speed: 0.21),
            Light(color: Color(hex: 0x0D4A3C), strength: 0.7, size: 1.6, place: UnitPoint(x: 1, y: 0.2), way: CGSize(width: 0.12, height: 0.12), speed: 0.17),
            Light(color: OnvoColor.lemon, strength: 0.34, size: 1.5, place: UnitPoint(x: 0.6, y: -0.08), way: CGSize(width: 0.2, height: 0.07), speed: 0.26),
            Light(color: Color(hex: 0xE9FFC4), strength: 0.1, size: 1.1, place: UnitPoint(x: 0.35, y: 0.3), way: CGSize(width: 0.16, height: 0.1), speed: 0.31),
        ] : [
            Light(color: Color(hex: 0xC1FB55), strength: 0.85, size: 1.3, place: UnitPoint(x: 0.2, y: 0.05), way: CGSize(width: 0.16, height: 0.08), speed: 0.21),
            Light(color: Color(hex: 0xA9EFD3), strength: 0.8, size: 1.3, place: UnitPoint(x: 0.95, y: 0.3), way: CGSize(width: 0.12, height: 0.12), speed: 0.17),
            Light(color: Color(hex: 0xF9FFB8), strength: 0.9, size: 0.95, place: UnitPoint(x: 0.6, y: 0.1), way: CGSize(width: 0.2, height: 0.08), speed: 0.26),
            Light(color: .white, strength: 0.8, size: 0.8, place: UnitPoint(x: 0.35, y: 0.5), way: CGSize(width: 0.16, height: 0.1), speed: 0.31),
        ]
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || phase != .active)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ground))
                for (index, light) in lights.enumerated() {
                    let angle = time * light.speed + Double(index) * 1.7, radius = size.width * light.size / 2
                    let middle = CGPoint(x: size.width * (light.place.x + light.way.width * cos(angle)),
                                         y: size.height * (light.place.y + light.way.height * sin(angle * 1.3)))
                    let fade = Gradient(stops: [.init(color: light.color.opacity(light.strength), location: 0),
                                                .init(color: light.color.opacity(light.strength * 0.55), location: 0.4),
                                                .init(color: light.color.opacity(0), location: 1)])
                    context.fill(Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius)),
                                 with: .radialGradient(fade, center: middle, startRadius: 0, endRadius: radius))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
