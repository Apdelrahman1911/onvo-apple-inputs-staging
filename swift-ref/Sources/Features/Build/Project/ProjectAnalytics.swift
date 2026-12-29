import Charts
import SwiftUI

/// How a game is doing, or all own games together: the same numbers as on the website, with one chart for the one that was tapped.
struct ProjectAnalytics: View {
    /// Nil for all of them.
    let project: Project?
    @State private var period = CreatorReport.Period.month
    @State private var reports: [CreatorReport.Period: LoadState<CreatorReport>] = [:]
    @State private var details: [CreatorReport.Period: LoadState<CreatorEngagement?>] = [:]
    @State private var panel = Panel.overview
    @State private var metric = Metric.plays
    @State private var sourceMetric = Metric.plays
    @Environment(AppModel.self) private var app

    enum Panel { case overview, audience, engagement, discovery }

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

        func count(_ source: CreatorReport.Source) -> Int {
            switch self {
            case .plays: source.starts
            case .players: source.players ?? 0
            case .opens: source.opens
            case .playtime: 0 // Playtime isn't attributed to a source.
            }
        }

        @MainActor func text(_ value: Int) -> String { self == .playtime ? InsightText.duration(value) : OnvoFormat.compact(value) }
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.section) {
            SegmentedPills(selection: $period, choices: CreatorReport.Period.allCases.map {
                Choice($0, InsightText.days($0.rawValue))
            }, fullWidth: true, label: tr("insights.reportingPeriod"))
            switch reports[period] ?? .idle {
            case .idle, .loading: skeleton
            case .failed(let error): ErrorState(error) { Task { await load(period) } }
            case .loaded(let report): content(report)
            }
        }
        .onvoAnimation(OnvoMotion.fade, value: period)
        .task(id: period) { await load(period) }
    }

    /// The two requests are independent. Changing a panel never reloads the period.
    private func load(_ period: CreatorReport.Period) async {
        async let summary: Void = loadSummary(period)
        async let detail: Void = loadDetail(period)
        _ = await (summary, detail)
    }

    private func loadSummary(_ period: CreatorReport.Period) async {
        if case .loaded = reports[period] { return }
        reports[period] = .loading
        do {
            let response = try await app.api.build.report(project?.id, period)
            if !Task.isCancelled { reports[period] = .loaded(response) }
        } catch {
            if !Task.isCancelled { reports[period, default: .idle].finish(.failure(error)) }
        }
    }

    private func loadDetail(_ period: CreatorReport.Period) async {
        if case .loaded = details[period] { return }
        details[period] = .loading
        do {
            let response = try await app.api.build.engagement(project?.id, period)
            if !Task.isCancelled { details[period] = .loaded(response) }
        } catch {
            if !Task.isCancelled { details[period, default: .idle].finish(.failure(error)) }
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
        let state = details[period] ?? .idle
        let detail = state.value ?? nil
        if !report.isEmpty || detail?.hasActivity == true {
            ChipBar(selection: $panel, choices: [
                Choice(.overview, tr("studio.tab.overview"), icon: .chart),
                Choice(.audience, tr("compose.visibility"), icon: .people),
                Choice(.engagement, tr("insights.engagement"), icon: .games),
                Choice(.discovery, tr("insights.discovery"), icon: .compass),
            ], label: tr("studio.tab.analytics"))
            .padding(.horizontal, -OnvoSpacing.page)

            switch panel {
            case .overview:
                overview(report)
                if let detail {
                    sessions(detail)
                } else if case .loaded = state, let timing = report.timing, timing.measuredStarts > 0 {
                    let seconds = Int((Double(timing.measuredSeconds) / Double(timing.measuredStarts)).rounded())
                    facts("insights.sessionQuality", [("insights.recordedAverage", InsightText.duration(seconds))])
                }
                if project == nil, !report.games.isEmpty {
                    let titles = ProjectBoard.of(app).projects.reduce(into: [String: String]()) { $0[$1.id] = $1.title }
                    topGames(report.games, titles: titles)
                }
            case .audience:
                if let detail { geography(detail) }
                audience(report.totals)
                if let detail { players(detail) }
                if report.retention.contains(where: { $0.share != nil }) { retention(report) }
                if let devices = detail?.devices { devicesPanel(devices) }
            case .engagement:
                more(report.totals)
                if let detail { engagement(detail, singleGame: project != nil) }
                if project != nil { versions(report.versions, releases: detail?.releases ?? []) }
            case .discovery:
                if !report.sources.isEmpty { sources(report) }
                if let detail { discovery(detail) }
                if !report.campaigns.isEmpty { campaigns(report.campaigns) }
                if report.sources.isEmpty, detail == nil, report.campaigns.isEmpty, case .loaded = state { empty }
            }
        } else if case .loaded = state {
            empty
        }
        switch state {
        case .idle, .loading: SkeletonBox(radius: OnvoRadius.card).frame(height: 160).skeleton()
        case .failed(let error): InlineErrorState(error: error) { Task { await loadDetail(period) } }
        case .loaded: EmptyView()
        }
    }

    private func overview(_ report: CreatorReport) -> some View {
        let selected = metric == .playtime && !report.hasPlaytime ? Metric.plays : metric
        return VStack(spacing: OnvoSpacing.sm) {
            InsightRow(label: tr("rooms.playingNow"), value: OnvoFormat.grouped(report.online))
                .padding(.horizontal, OnvoSpacing.sm)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: OnvoSpacing.sm), GridItem(.flexible())], spacing: OnvoSpacing.sm) {
                ForEach(Metric.allCases) { tile($0, report, isOn: $0 == selected) }
            }
            if let timing = report.timing, report.totals.starts > 0 {
                HStack {
                    Text(tr("studio.insights.withTime")).foregroundStyle(OnvoColor.textSecondary)
                    Spacer()
                    Text(verbatim: OnvoFormat.leftToRight("\(OnvoFormat.grouped(timing.measuredStarts)) / \(OnvoFormat.grouped(report.totals.starts))"))
                        .foregroundStyle(OnvoColor.text).monospacedDigit()
                }
                .onvoFont(.callout)
                .padding(.horizontal, OnvoSpacing.sm)
                .accessibilityElement(children: .combine)
            }
            chart(report, metric: selected)
        }
    }

    private func tile(_ item: Metric, _ report: CreatorReport, isOn: Bool) -> some View {
        let now = item.value(report.totals), before = item.value(report.previous)
        let missing = item == .playtime && !report.hasPlaytime
        return Button { withOnvoAnimation { metric = item } } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(tr(item.key)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).lineLimit(1)
                Text(verbatim: missing ? "—" : item.text(now)).onvoFont(.title).foregroundStyle(OnvoColor.text).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                InsightChange(now: now, before: missing ? 0 : before)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(OnvoColor.card, in: RoundedRectangle.onvo(OnvoRadius.xl))
            .overlay { RoundedRectangle.onvo(OnvoRadius.xl).strokeBorder(isOn ? OnvoColor.ring : .clear, lineWidth: 1.6) }
        }
        .buttonStyle(.pressable)
        .disabled(missing)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isOn)
    }

    private func chart(_ report: CreatorReport, metric: Metric) -> some View {
        Chart(report.daily) { day in
            let value = Double(metric.value(day.metrics))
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
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { tick in
                AxisGridLine().foregroundStyle(OnvoColor.hairline)
                AxisValueLabel {
                    if let value = tick.as(Double.self) {
                        let amount = metric.text(Int(value.rounded()))
                        Text(verbatim: amount).font(OnvoFont.font(.regular, size: 11)).foregroundStyle(OnvoColor.textTertiary)
                    }
                }
            }
        }
        .environment(\.timeZone, .gmt)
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
        let choices: [Metric] = report.sources.allSatisfy { $0.players != nil } ? [.plays, .players, .opens] : [.plays, .opens]
        let selection = choices.contains(sourceMetric) ? sourceMetric : .plays
        let rows = report.sources.sorted { selection.count($0) > selection.count($1) }
        let maxValue = rows.first.map(selection.count) ?? 0
        return section(tr("studio.insights.sources")) {
            SegmentedPills(selection: Binding(get: { selection }, set: { sourceMetric = $0 }),
                           choices: choices.map { Choice($0, tr($0.key)) }, size: .compact,
                           fullWidth: true, label: tr("studio.insights.sources"))
            ForEach(rows) { row in
                InsightBar(label: InsightText.source(row.source), value: selection.count(row), maximum: maxValue)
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
                        if row.cohort > 0 {
                            Text(verbatim: OnvoFormat.leftToRight("\(InsightText.count(row.retained)) / \(InsightText.count(row.cohort))"))
                                .onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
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
        facts("studio.insights.habits", [
            ("studio.insights.returning", InsightText.count(totals.returning)),
            ("insights.playsPerPlayer", totals.players > 0 ? OnvoFormat.average(Double(totals.starts) / Double(totals.players)) : "—"),
            ("insights.multiplayerPlays", InsightText.fraction(totals.multiplayer, totals.starts)),
            ("studio.insights.rooms", InsightText.count(totals.rooms)),
            ("studio.insights.joins", InsightText.count(totals.joins)),
            ("studio.insights.saves", InsightText.count(totals.saves)),
            ("studio.insights.shares", InsightText.count(totals.shares)),
            ("studio.insights.ratings", InsightText.count(totals.ratings)),
            ("insights.plusAndCreatorPlayersWho", InsightText.count(totals.memberLikes)),
            ("studio.insights.impressions", InsightText.count(totals.impressions)),
            ("studio.insights.errors", InsightText.count(totals.errors)),
        ])
    }

    func emptyBreakdown(_ title: String, _ key: String) -> some View {
        section(tr(title)) { InsightNote(key) }
    }

    func facts(_ key: String, _ rows: [(String, String)], note: String? = nil) -> some View {
        section(tr(key)) {
            InsightFacts(rows: rows)
            if let note { InsightNote(note) }
        }
    }

    func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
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
enum InsightText {
    private static var locale: Locale { AppLocale.current.format() }

    static func percent(_ share: Double) -> String { share.formatted(.percent.precision(.fractionLength(0...1)).locale(locale)) }

    static func duration(_ seconds: Int) -> String {
        let hours = Double(seconds) / 3600
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = hours >= 1 ? [.hours, .minutes] : seconds >= 60 ? [.minutes, .seconds] : [.seconds]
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
        case "direct": tr("studio.insights.from.direct")
        case "recommended": tr("feed.home.forYou")
        default: tr("insights.unattributed")
        }
    }
}
