import Charts
import SwiftUI

/// How a game is doing, or all own games together: the same numbers as on the website, with one chart for the one that was tapped.
struct ProjectAnalytics: View {
    /// Nil for all of them.
    let project: Project?
    @State private var period = CreatorReport.Period.month
    @State private var reports: [CreatorReport.Period: LoadState<CreatorReport>] = [:]
    @State private var metric = Metric.plays
    @Environment(AppModel.self) private var app

    enum Metric: CaseIterable, Identifiable {
        case plays, players, playtime, opens

        var id: Self { self }
        var key: String {
            switch self {
            case .plays: "studio.insights.plays"
            case .players: "studio.store.details.players"
            case .playtime: "studio.insights.playtime"
            case .opens: "studio.insights.opens"
            }
        }

        func value(_ metrics: CreatorReport.Metrics) -> Int {
            switch self {
            case .plays: metrics.starts
            case .players: metrics.players
            case .playtime: metrics.seconds
            case .opens: metrics.opens
            }
        }

        @MainActor func text(_ value: Int) -> String { self == .playtime ? InsightText.duration(value) : OnvoFormat.compact(value) }
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.section) {
            Picker(tr("studio.tab.analytics"), selection: $period) {
                ForEach(CreatorReport.Period.allCases, id: \.self) { Text(verbatim: InsightText.days($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented)
            switch reports[period] ?? .idle {
            case .idle, .loading: skeleton
            case .failed(let error): ErrorState(error) { Task { await load(again: true) } }
            case .loaded(let report): if report.isEmpty { empty } else { content(report) }
            }
        }
        .onvoAnimation(OnvoMotion.fade, value: period)
        .task(id: period) { await load() }
    }

    private func load(again: Bool = false) async {
        let period = period
        if !again, reports[period]?.value != nil { return }
        reports[period] = .loading
        do {
            reports[period] = .loaded(try await app.api.build.report(project?.id, period))
        } catch {
            guard let error = APIError.shown(error) else { return reports[period] = .idle }
            reports[period] = .failed(error)
        }
    }

    private var empty: some View {
        EmptyState(icon: .chart, title: tr("studio.insights.empty"),
                   message: tr(project.map { $0.live == nil && $0.link == nil } == true ? "studio.insights.empty.new" : "studio.insights.empty.body"))
    }

    private var skeleton: some View {
        VStack(spacing: OnvoSpacing.md) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: OnvoSpacing.sm), GridItem(.flexible())], spacing: OnvoSpacing.sm) {
                ForEach(0..<4, id: \.self) { _ in SkeletonBox(radius: OnvoRadius.xl).frame(height: 92) }
            }
            SkeletonBox(radius: OnvoRadius.card).frame(height: 230)
        }
        .skeleton()
    }

    // MARK: Numbers

    @ViewBuilder
    private func content(_ report: CreatorReport) -> some View {
        VStack(spacing: OnvoSpacing.sm) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: OnvoSpacing.sm), GridItem(.flexible())], spacing: OnvoSpacing.sm) {
                ForEach(Metric.allCases) { tile($0, report) }
            }
            chart(report)
        }
        audience(report.totals)
        if report.sources.contains(where: { $0.starts > 0 }) { sources(report) }
        if report.retention.contains(where: { $0.share != nil }) { retention(report) }
        more(report.totals)
    }

    private func tile(_ item: Metric, _ report: CreatorReport) -> some View {
        let now = item.value(report.totals), before = item.value(report.previous), isOn = item == metric
        return Button { withOnvoAnimation { metric = item } } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(tr(item.key)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).lineLimit(1)
                Text(verbatim: item.text(now)).onvoFont(.title).foregroundStyle(OnvoColor.text).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                InsightChange(now: now, before: before)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(OnvoColor.card, in: RoundedRectangle.onvo(OnvoRadius.xl))
            .overlay { RoundedRectangle.onvo(OnvoRadius.xl).strokeBorder(isOn ? OnvoColor.ring : .clear, lineWidth: 1.6) }
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isOn)
    }

    private func chart(_ report: CreatorReport) -> some View {
        Chart(report.daily) { day in
            let value = metric == .playtime ? Double(metric.value(day.metrics)) / 60 : Double(metric.value(day.metrics))
            AreaMark(x: .value("", day.date, unit: .day), y: .value(tr(metric.key), value))
                .foregroundStyle(LinearGradient(colors: [OnvoColor.action.opacity(0.5), OnvoColor.action.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("", day.date, unit: .day), y: .value(tr(metric.key), value))
                .foregroundStyle(OnvoColor.ring)
                .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(AppLocale.current.format())).font(OnvoFont.font(.regular, size: 11)).foregroundStyle(OnvoColor.textTertiary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(OnvoColor.hairline)
                AxisValueLabel().font(OnvoFont.font(.regular, size: 11)).foregroundStyle(OnvoColor.textTertiary)
            }
        }
        .frame(height: 200)
        .padding(OnvoSpacing.lg)
        .cardSurface()
        .accessibilityLabel(tr(metric.key))
    }

    // MARK: Parts

    private func audience(_ totals: CreatorReport.Metrics) -> some View {
        let groups: [(name: String, value: Int, color: Color)] = [
            (tr("studio.insights.guests"), totals.guests, Color(light: 0x4DB6C4, dark: 0x6FD3E0)), (tr("studio.insights.free"), totals.free, OnvoColor.text),
            ("Plus", totals.plus, OnvoColor.ring), ("Creator", totals.creators, Color(light: 0x8A6CF0, dark: 0xAE97FF)),
        ]
        let all = max(groups.reduce(0) { $0 + $1.value }, 1)
        return section(tr("studio.insights.audience")) {
            GeometryReader { space in
                HStack(spacing: 3) {
                    ForEach(groups.filter { $0.value > 0 }, id: \.name) { group in
                        Capsule().fill(group.color).frame(width: max((space.size.width - 9) * CGFloat(group.value) / CGFloat(all), 6))
                    }
                }
            }
            .frame(height: 12)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            ForEach(groups, id: \.name) { group in
                HStack(spacing: 10) {
                    Circle().fill(group.color).frame(width: 9, height: 9)
                    Text(verbatim: group.name).foregroundStyle(OnvoColor.text)
                    Spacer()
                    Text(verbatim: OnvoFormat.compact(group.value)).foregroundStyle(OnvoColor.text).monospacedDigit()
                    Text(verbatim: InsightText.percent(Double(group.value) / Double(all))).foregroundStyle(OnvoColor.textSecondary).monospacedDigit().frame(minWidth: 44, alignment: .trailing)
                }
                .onvoFont(.callout)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func sources(_ report: CreatorReport) -> some View {
        let rows = report.sources.filter { $0.starts > 0 }.sorted { $0.starts > $1.starts }.prefix(6), most = max(rows.first?.starts ?? 1, 1)
        return section(tr("studio.insights.sources")) {
            ForEach(Array(rows)) { row in
                VStack(spacing: 7) {
                    HStack {
                        Text(verbatim: InsightText.source(row.source)).foregroundStyle(OnvoColor.text)
                        Spacer()
                        Text(verbatim: OnvoFormat.compact(row.starts)).foregroundStyle(OnvoColor.textSecondary).monospacedDigit()
                    }
                    .onvoFont(.callout)
                    GeometryReader { space in
                        Capsule().fill(OnvoColor.fill).overlay(alignment: .leading) {
                            Capsule().fill(OnvoColor.ring).frame(width: max(space.size.width * CGFloat(row.starts) / CGFloat(most), 6))
                        }
                    }
                    .frame(height: 6)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func retention(_ report: CreatorReport) -> some View {
        section(tr("studio.insights.retention")) {
            HStack(spacing: OnvoSpacing.sm) {
                ForEach(report.retention) { row in
                    VStack(spacing: 3) {
                        Text(verbatim: row.share.map(InsightText.percent) ?? "–").onvoFont(.title2).foregroundStyle(OnvoColor.text).monospacedDigit()
                        Text(tr("studio.insights.day", ["number": row.day])).onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.lg))
                    .accessibilityElement(children: .combine)
                }
            }
            Text(tr("studio.insights.retention.note")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
        }
    }

    private func more(_ totals: CreatorReport.Metrics) -> some View {
        let rows: [(String, Int)] = [("studio.insights.returning", totals.returning), ("studio.insights.rooms", totals.rooms), ("studio.insights.joins", totals.joins),
                                     ("studio.insights.saves", totals.saves), ("studio.insights.shares", totals.shares), ("studio.insights.ratings", totals.ratings),
                                     ("studio.insights.impressions", totals.impressions), ("studio.insights.errors", totals.errors)]
        return section(tr("studio.insights.habits")) {
            ForEach(rows, id: \.0) { key, value in
                HStack {
                    Text(tr(key)).foregroundStyle(OnvoColor.text)
                    Spacer()
                    Text(verbatim: OnvoFormat.compact(value)).foregroundStyle(key.hasSuffix("errors") && value > 0 ? OnvoColor.danger : OnvoColor.textSecondary).monospacedDigit()
                }
                .onvoFont(.callout)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(title)
            VStack(alignment: .leading, spacing: 14) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(OnvoSpacing.lg)
                .cardSurface()
        }
    }
}

/// More or less than in the same time before.
private struct InsightChange: View {
    let now: Int
    let before: Int

    var body: some View {
        let share = before > 0 ? Double(now - before) / Double(before) : nil
        HStack(spacing: 3) {
            if let share, abs(share) >= 0.005 {
                Icon(share > 0 ? .arrowUp : .arrowDown, size: 13)
                Text(verbatim: InsightText.percent(abs(share)))
            } else {
                Text(verbatim: before == 0 ? " " : InsightText.percent(0))
            }
        }
        .onvoFont(.caption, weight: .semibold)
        .monospacedDigit()
        .foregroundStyle((share ?? 0) >= 0 ? OnvoColor.accent : OnvoColor.textSecondary)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private enum InsightText {
    private static var locale: Locale { AppLocale.current.format() }

    static func percent(_ share: Double) -> String { share.formatted(.percent.precision(.fractionLength(0)).locale(locale)) }

    static func duration(_ seconds: Int) -> String {
        let hours = Double(seconds) / 3600
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = hours >= 1 ? [.hours] : seconds >= 60 ? [.minutes] : [.seconds]
        return Duration.seconds(seconds).formatted(.units(allowed: allowed, width: .narrow, fractionalPart: .hide).locale(locale))
    }

    /// "7 days"
    static func days(_ count: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let format = DateComponentsFormatter()
        format.calendar = calendar
        format.allowedUnits = [.day]
        format.unitsStyle = .full
        return format.string(from: DateComponents(day: count)) ?? "\(count)"
    }

    static func source(_ source: String) -> String {
        switch source {
        case "store": tr("studio.section.store")
        case "story": tr("studio.insights.from.story")
        case "dm": tr("studio.insights.from.dm")
        case "room": tr("studio.insights.from.room")
        case "timeline": tr("studio.insights.from.timeline")
        case "profile": tr("studio.insights.from.profile")
        case "link": tr("studio.insights.from.link")
        case "external": tr("studio.insights.from.external")
        default: tr("studio.insights.from.direct")
        }
    }
}
