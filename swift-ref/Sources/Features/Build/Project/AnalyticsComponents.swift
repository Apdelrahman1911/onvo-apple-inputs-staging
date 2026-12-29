import SwiftUI

struct InsightRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: OnvoSpacing.sm) {
            Text(verbatim: label).foregroundStyle(OnvoColor.textSecondary)
            Spacer(minLength: 0)
            Text(verbatim: value).foregroundStyle(OnvoColor.text).monospacedDigit()
                .multilineTextAlignment(.trailing).layoutPriority(1)
        }
        .onvoFont(.callout)
        .accessibilityElement(children: .combine)
    }
}

struct InsightFacts: View {
    let rows: [(String, String)]

    var body: some View {
        ForEach(rows, id: \.0) { key, value in
            InsightRow(label: tr(key), value: value)
        }
    }
}

struct InsightNote: View {
    private let key: String

    init(_ key: String) { self.key = key }

    var body: some View {
        Text(tr(key, ["count": CreatorEngagement.minimumAudience]))
            .onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
    }
}

struct InsightBar: View {
    let label: String
    let value: Int
    let maximum: Int

    var body: some View {
        VStack(spacing: 7) {
            InsightRow(label: label, value: InsightText.count(value))
            GeometryReader { space in
                Capsule().fill(OnvoColor.fill).overlay(alignment: .leading) {
                    if value > 0 {
                        Capsule().fill(OnvoColor.ring).frame(width: max(space.size.width * CGFloat(value) / CGFloat(max(maximum, value)), 4))
                    }
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
    }
}

/// Limit the number of flag downloads and level rows for large reports.
struct InsightList<Row: Identifiable, Content: View>: View {
    let rows: [Row]
    @ViewBuilder let content: (Row) -> Content
    @State private var limit = 6

    var body: some View {
        ForEach(rows.prefix(limit)) { row in content(row) }
        if rows.count > limit {
            Button(tr("feed.card.showMore")) { withOnvoAnimation { limit += 12 } }
                .onvoFont(.callout, weight: .semibold)
                .foregroundStyle(OnvoColor.accent)
                .buttonStyle(.pressable)
        }
    }
}

extension InsightText {
    static func count(_ value: Int) -> String { OnvoFormat.grouped(value) }

    static func fraction(_ count: Int, _ total: Int) -> String {
        guard total > 0 else { return "—" }
        let parts = OnvoFormat.leftToRight("\(OnvoFormat.grouped(count)) / \(OnvoFormat.grouped(total))")
        return parts + " · " + percent(Double(count) / Double(total))
    }

    static func millis(_ total: Int, samples: Int = 1) -> String {
        guard samples > 0 else { return "—" }
        let ms = Int((Double(total) / Double(samples)).rounded())
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = ms < 1000 ? [.milliseconds] : ms >= 60_000 ? [.minutes, .seconds] : [.seconds]
        return Duration.milliseconds(ms).formatted(.units(allowed: allowed, width: .narrow,
            fractionalPart: (1000..<60_000).contains(ms) ? .show(length: 1) : .hide).locale(AppLocale.current.format()))
    }

    static func utc(_ timestamp: Int) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute().locale(AppLocale.current.format())
        style.timeZone = .gmt
        return Date(timeIntervalSince1970: Double(timestamp) / 1000).formatted(style)
    }
}
