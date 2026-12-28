import SwiftUI
import UIKit

/// A voice as light around a round thing: the own microphone, or the face of somebody who talks.
///
/// Core Animation draws it. SwiftUI lays nothing out while it moves, so the glass of the bar and
/// the game behind it do not feel a loud room. A display link follows the loudness with a fast
/// rise and a slow fall, and rests as soon as it is quiet.
struct VoiceAura: UIViewRepresentable {
    enum Source: Equatable {
        /// Loudness from 0 to 1, as it is measured.
        case level(Double)
        /// Only known: somebody talks. The movement is made up, and calm.
        case talking(Bool)
    }

    let source: Source
    /// How far the outer light reaches, as a part of the size.
    var reach: CGFloat = 0.62
    /// A thin line right at the edge, for faces.
    var hasRim = false

    func makeUIView(context: Context) -> VoiceAuraView { VoiceAuraView(reach: reach, hasRim: hasRim) }

    func updateUIView(_ view: VoiceAuraView, context: Context) {
        view.isStill = context.environment.accessibilityReduceMotion
        view.follow(source)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: VoiceAuraView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 36, height: 36))
    }
}

/// The movement on its own, without a screen: rises in a moment, falls in a third of a second.
struct VoiceGlide: Equatable {
    private(set) var value = 0.0
    var target = 0.0

    private static let rise = 0.045, fall = 0.22

    /// - Parameter seconds: since the last step. The result does not depend on the frame rate.
    mutating func step(_ seconds: Double) {
        let time = target > value ? Self.rise : Self.fall
        value += (target - value) * (1 - exp(-max(seconds, 0) / time))
        if abs(target - value) < 0.002 { value = target }
    }

    var isResting: Bool { value == 0 && target == 0 }

    /// Loudness of somebody whose voice is not measured here: a few slow waves on top of each
    /// other, so that it never repeats while one looks.
    static func murmur(at time: Double) -> Double {
        let wave = sin(time * 7.1) * 0.22 + sin(time * 11.3 + 1.7) * 0.16 + sin(time * 3.2 + 0.6) * 0.12
        return min(0.95, max(0.2, 0.52 + wave))
    }
}

final class VoiceAuraView: UIView {
    /// With Reduce Motion the light only comes and goes.
    var isStill = false

    private let reach: CGFloat
    private let glow = CAGradientLayer()
    private let disc = CALayer()
    private let rim = CAShapeLayer()
    private var glide = VoiceGlide()
    private var source = VoiceAura.Source.talking(false)
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    init(reach: CGFloat, hasRim: Bool) {
        self.reach = reach
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        clipsToBounds = false
        let color = UIColor(OnvoColor.lemon)
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.colors = [0.75, 0.42, 0.12, 0].map { color.withAlphaComponent($0).cgColor }
        glow.locations = [0.3, 0.55, 0.8, 1]
        disc.backgroundColor = color.withAlphaComponent(0.42).cgColor
        rim.fillColor = nil
        rim.strokeColor = color.cgColor
        rim.lineWidth = 2.5
        rim.isHidden = !hasRim
        for part in [glow, disc, rim] {
            part.opacity = 0
            layer.addSublayer(part)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Made in code") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let middle = CGPoint(x: bounds.midX, y: bounds.midY)
        let wide = CGSize(width: bounds.width * (1 + reach), height: bounds.height * (1 + reach))
        glow.bounds = CGRect(origin: .zero, size: wide)
        glow.cornerRadius = wide.width / 2
        disc.bounds = bounds
        disc.cornerRadius = bounds.width / 2
        rim.bounds = bounds
        rim.path = UIBezierPath(ovalIn: bounds.insetBy(dx: -2.5, dy: -2.5)).cgPath
        for part in [glow, disc, rim] { part.position = middle }
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { rest() } else { wake() }
    }

    func follow(_ source: VoiceAura.Source) {
        self.source = source
        if case .level(let level) = source { glide.target = min(1, max(0, level)) }
        wake()
    }

    // MARK: Movement

    private var isWanted: Bool {
        if case .talking(true) = source { return true }
        return !glide.isResting
    }

    private func wake() {
        guard link == nil, window != nil, isWanted else { return }
        let link = CADisplayLink(target: Relay(self), selector: #selector(Relay.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
        last = CACurrentMediaTime()
    }

    private func rest() {
        link?.invalidate()
        link = nil
    }

    fileprivate func tick(_ link: CADisplayLink) {
        if case .talking(let isTalking) = source {
            glide.target = isTalking ? (isStill ? 0.6 : VoiceGlide.murmur(at: link.timestamp)) : 0
        }
        // After a pause of the app one step is not a second long.
        glide.step(min(link.timestamp - last, 0.1))
        last = link.timestamp
        draw()
        if !isWanted { rest() }
    }

    private func draw() {
        let loud = glide.value
        let size = isStill ? 0.6 : loud
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.opacity = Float(min(1, loud * 1.5))
        glow.setAffineTransform(CGAffineTransform(scaleX: 0.72 + 0.34 * size, y: 0.72 + 0.34 * size))
        disc.opacity = Float(min(1, loud * 2.4))
        disc.setAffineTransform(CGAffineTransform(scaleX: 1 + 0.2 * size, y: 1 + 0.2 * size))
        rim.opacity = Float(min(1, loud * 4))
        CATransaction.commit()
    }

    /// A display link holds its target. This one lets the view go.
    private final class Relay: NSObject {
        private weak var view: VoiceAuraView?
        init(_ view: VoiceAuraView) { self.view = view }

        @MainActor @objc func tick(_ link: CADisplayLink) {
            guard let view else { return link.invalidate() }
            view.tick(link)
        }
    }
}

/// Who talks right now, as four small bars that move with a voice. Nothing while it is quiet.
struct VoiceBars: View {
    var isMoving = true
    var height: CGFloat = 11
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving || reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            Canvas { canvas, size in
                let width = size.width / 7
                for bar in 0 ..< 4 {
                    let loud = reduceMotion ? [0.5, 0.9, 0.7, 0.4][bar] : VoiceGlide.murmur(at: time * 1.15 + Double(bar) * 1.9)
                    let tall = max(width, size.height * loud)
                    let box = CGRect(x: CGFloat(bar) * width * 2, y: (size.height - tall) / 2, width: width, height: tall)
                    canvas.fill(Path(roundedRect: box, cornerRadius: width / 2), with: .foreground)
                }
            }
        }
        .frame(width: height * 1.25, height: height)
        .accessibilityHidden(true)
    }
}
