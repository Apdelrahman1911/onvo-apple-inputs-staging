import SwiftUI

/// Placeholders with the shape of the content that is loading.
///
///     SkeletonList(6) { SkeletonRow() }
///
/// Single shapes (`SkeletonLine`, `SkeletonBox`, `SkeletonCircle`) build new ones. Put
/// `.skeleton()` once around the whole placeholder to light it and to name it for VoiceOver.
extension View {
    func skeleton() -> some View {
        redacted(reason: .placeholder)
            .modifier(Shimmer())
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("common.loading"))
    }
}

/// A soft band of light. Its place comes from the clock, so every placeholder on the
/// screen shimmers in step without sharing any state.
private struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.mask {
                TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                    band(at: Self.progress(timeline.date))
                }
            }
        }
    }

    private static func progress(_ date: Date) -> Double {
        let period = 1.7
        return date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
    }

    private func band(at progress: Double) -> some View {
        // From fully before the leading edge to fully past the trailing one.
        let center = progress * 2.4 - 0.7
        return LinearGradient(
            stops: [
                .init(color: .black.opacity(0.62), location: 0),
                .init(color: .black, location: 0.5),
                .init(color: .black.opacity(0.62), location: 1),
            ],
            startPoint: UnitPoint(x: center - 0.45, y: 0.4),
            endPoint: UnitPoint(x: center + 0.45, y: 0.6))
    }
}

// MARK: - Shapes

struct SkeletonLine: View {
    /// Without a width the line fills the row.
    var width: CGFloat?
    var height: CGFloat = 12

    var body: some View {
        Capsule()
            .fill(OnvoColor.fillPressed)
            .frame(maxWidth: width ?? .infinity)
            .frame(height: height)
    }
}

struct SkeletonCircle: View {
    var size: CGFloat = 44

    var body: some View {
        Circle().fill(OnvoColor.fillPressed).frame(width: size, height: size)
    }
}

struct SkeletonBox: View {
    var radius: CGFloat = OnvoRadius.xl

    /// Size it from outside with `frame` or `aspectRatio`.
    var body: some View {
        RoundedRectangle.onvo(radius).fill(OnvoColor.fillPressed)
    }
}

/// A paragraph: full lines and a shorter last one.
struct SkeletonText: View {
    var lines = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(0..<max(lines - 1, 0), id: \.self) { _ in SkeletonLine() }
            SkeletonLine(width: 170)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Compositions

/// Repeats one placeholder and lights and announces them together.
struct SkeletonList<Row: View>: View {
    private let count: Int
    private let spacing: CGFloat
    private let row: Row

    init(_ count: Int = 6, spacing: CGFloat = OnvoSpacing.lg, @ViewBuilder row: () -> Row) {
        self.count = count
        self.spacing = spacing
        self.row = row()
    }

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(0..<count, id: \.self) { _ in row }
        }
        .skeleton()
    }
}

/// A person, a conversation or a notification.
struct SkeletonRow: View {
    /// Zero leaves the picture out.
    var avatar: CGFloat = 48

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            if avatar > 0 { SkeletonCircle(size: avatar) }
            VStack(alignment: .leading, spacing: 9) {
                SkeletonLine(width: 130)
                SkeletonLine(width: 210, height: 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, OnvoSpacing.page)
    }
}

/// A game in a grid, which is nothing but its art.
struct SkeletonGameCard: View {
    var body: some View { SkeletonBox(radius: OnvoRadius.xxl).aspectRatio(GameCard.Size.small.aspect, contentMode: .fit) }
}

/// A post in the feed.
struct SkeletonPost: View {
    var showsMedia = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            SkeletonCircle(size: 40)
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SkeletonLine(width: 140)
                SkeletonText()
                if showsMedia { SkeletonBox(radius: OnvoRadius.xxl).aspectRatio(16 / 9, contentMode: .fit) }
            }
        }
    }
}
