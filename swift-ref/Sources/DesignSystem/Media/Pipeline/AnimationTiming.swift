import Foundation

/// The order and pace of an animated picture.
///
/// `UIImage` shows all frames equally long. A frame that stays longer is repeated instead,
/// which costs no memory because the repeats share one bitmap.
struct AnimationTiming: Equatable {
    /// Frames of the file that are decoded.
    let kept: [Int]
    /// Positions in `kept`, one per tick of the animation.
    let schedule: [Int]
    let duration: TimeInterval

    /// Uneven delays need very short ticks. From here on the pace is rounded instead, so a
    /// strange file can not ask for millions of them.
    static let mostTicks = 2000

    /// - Parameter every: 1 keeps all frames, 2 every second one. Kept frames also take the
    ///   time of the dropped ones, so the animation is as long as before.
    init(delays: [TimeInterval], every step: Int = 1) {
        let hundredths = delays.map(Self.hundredths)
        kept = Array(stride(from: 0, to: delays.count, by: max(1, step)))
        let times = kept.map { hundredths[$0..<min($0 + max(1, step), hundredths.count)].reduce(0, +) }
        let total = times.reduce(0, +)
        let tick = max(1, times.reduce(0, Self.commonDivisor), total / Self.mostTicks)
        schedule = times.enumerated().flatMap { Array(repeating: $0.offset, count: max(1, $0.element / tick)) }
        duration = Double(total) / 100
    }

    /// Files with a delay of zero or one hundredth mean "as fast as usual": browsers use a tenth.
    private static func hundredths(_ delay: TimeInterval) -> Int {
        guard delay.isFinite else { return 10 }
        let value = Int((min(delay, 3600) * 100).rounded())
        return value <= 1 ? 10 : value
    }

    private static func commonDivisor(_ a: Int, _ b: Int) -> Int {
        b == 0 ? a : commonDivisor(b, a % b)
    }
}
