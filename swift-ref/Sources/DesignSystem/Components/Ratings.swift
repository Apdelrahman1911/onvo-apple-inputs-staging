import SwiftUI

/// Five stars filled to a value, for showing a rating.
struct RatingStars: View {
    private let value: Double
    private let baseSize: CGFloat
    /// What `baseSize` grows to with Dynamic Type, inside `Icon` and here.
    @ScaledMetric private var size: CGFloat

    init(_ value: Double, size: CGFloat = 16) {
        self.value = min(max(value, 0), 5)
        baseSize = size
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        HStack(spacing: size * 0.14) {
            ForEach(0..<5, id: \.self) { index in
                star(filled: min(max(value - Double(index), 0), 1))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ui.rating.value", ["average": RatingFormat.average(value)]))
    }

    private func star(filled fraction: Double) -> some View {
        Icon(.star, filled: true, size: baseSize)
            .foregroundStyle(OnvoColor.fillPressed)
            .overlay {
                Icon(.star, filled: true, size: baseSize)
                    .foregroundStyle(OnvoColor.star)
                    // Leading, so a half star fills from the right in Arabic.
                    .mask(alignment: .leading) { Rectangle().frame(width: size * fraction) }
            }
    }
}

/// One star and a number, for cards and lines of facts: ★ 4.7
struct RatingLabel: View {
    private let average: Double
    private let count: Int?

    /// - Parameter count: how many people rated, in brackets.
    init(_ average: Double, count: Int? = nil) {
        self.average = average
        self.count = count
    }

    var body: some View {
        HStack(spacing: 4) {
            Icon(.star, filled: true, size: 15).foregroundStyle(OnvoColor.star)
            Text(verbatim: RatingFormat.average(average)).onvoLabelFont(.meta, weight: .semibold)
            if let count {
                Text(verbatim: "(\(count))").onvoLabelFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ui.rating.value", ["average": RatingFormat.average(average)]))
        .accessibilityValue(count.map { tr("ui.rating.count", count: $0) } ?? "")
    }
}

enum RatingFormat {
    /// "4.7" with Latin digits in both languages, like on the web.
    static func average(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en")))
    }
}

/// Stars to rate with. Tap one, or slide across them. Tapping the current rating clears it.
///
///     RatingInput(game.myRating) { stars in Task { await model.rate(stars) } }
struct RatingInput: View {
    private let rating: Int?
    private let size: CGFloat
    private let onRate: (Int?) -> Void

    init(_ rating: Int?, size: CGFloat = 32, onRate: @escaping (Int?) -> Void) {
        self.rating = rating
        self.size = size
        self.onRate = onRate
    }

    var body: some View {
        RatingStrip(rating: rating ?? 0, size: size, onRate: onRate)
            // Five larger stars would not fit next to each other on a phone.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

private struct RatingStrip: View {
    let rating: Int
    let baseSize: CGFloat
    let onRate: (Int?) -> Void
    /// What `baseSize` grows to with Dynamic Type, inside `Icon` and here.
    @ScaledMetric private var size: CGFloat
    /// The star under the finger. Nothing is sent before it lifts.
    @State private var preview: Int?
    @GestureState private var isSliding = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.layoutDirection) private var direction

    init(rating: Int, size: CGFloat, onRate: @escaping (Int?) -> Void) {
        self.rating = rating
        baseSize = size
        self.onRate = onRate
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { star in
                // Not a button: one would also fire at the end of a short slide.
                mark(star).onTapGesture { onRate(star == rating ? nil : star) }
            }
        }
        .simultaneousGesture(slide)
        // A slide the system interrupts leaves no rating behind.
        .onChange(of: isSliding) { _, isSliding in if !isSliding { preview = nil } }
        .opacity(isEnabled ? 1 : 0.42)
        .onvoAnimation(OnvoMotion.control, value: shown)
        .sensoryFeedback(.selection, trigger: shown)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ui.rating.yours"))
        .accessibilityValue(rating > 0 ? tr("ui.rating.stars", count: rating) : tr("ui.rating.none"))
        .accessibilityAdjustableAction { change in
            switch change {
            case .increment: if rating < 5 { onRate(rating + 1) }
            case .decrement: if rating > 0 { onRate(rating > 1 ? rating - 1 : nil) }
            @unknown default: break
            }
        }
    }

    private var shown: Int { preview ?? rating }
    private var starWidth: CGFloat { max(size + 10, OnvoSize.touch) }

    private func mark(_ star: Int) -> some View {
        let isOn = star <= shown
        return Icon(.star, filled: isOn, size: baseSize)
            .foregroundStyle(isOn ? OnvoColor.star : OnvoColor.textTertiary)
            .scaleEffect(preview == star ? 1.18 : 1)
            .frame(width: starWidth, height: max(size, OnvoSize.touch))
            .contentShape(Rectangle())
    }

    private var slide: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($isSliding) { _, isSliding, _ in isSliding = true }
            .onChanged { value in
                // A finger that is scrolling the page must not leave a rating behind.
                let isSideways = abs(value.translation.width) > abs(value.translation.height)
                guard preview != nil || isSideways else { return }
                preview = star(at: value.location.x)
            }
            .onEnded { _ in
                guard let star = preview else { return }
                preview = nil
                if star != rating { onRate(star) }
            }
    }

    private func star(at x: CGFloat) -> Int {
        let distance = direction == .rightToLeft ? starWidth * 5 - x : x
        return min(max(Int(distance / starWidth) + 1, 1), 5)
    }
}

/// How the ratings are spread, five stars first.
struct RatingBars: View {
    private let distribution: [Int]

    /// - Parameter distribution: number of ratings from 5 stars down to 1, as the server sends it.
    init(_ distribution: [Int]) { self.distribution = Array(distribution.prefix(5)) }

    var body: some View {
        let total = max(distribution.reduce(0, +), 1)
        VStack(spacing: 7) {
            ForEach(Array(distribution.enumerated()), id: \.offset) { index, count in
                bar(stars: 5 - index, count: count, share: Double(count) / Double(total))
            }
        }
    }

    private func bar(stars: Int, count: Int, share: Double) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: "\(stars)")
                .onvoFont(.caption)
                .monospacedDigit()
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(minWidth: 10)
            GeometryReader { proxy in
                Capsule()
                    .fill(OnvoColor.fillPressed)
                    .overlay(alignment: .leading) {
                        // Even one rating among thousands leaves a visible mark.
                        Capsule().fill(OnvoColor.text).frame(width: count > 0 ? max(proxy.size.width * share, 5) : 0)
                    }
            }
            .frame(height: 5)
        }
        .onvoAnimation(value: share)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ui.rating.stars", count: stars))
        .accessibilityValue(tr("ui.rating.count", count: count))
    }
}
