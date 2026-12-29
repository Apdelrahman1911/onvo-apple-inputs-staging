import SwiftUI

extension ProjectAnalytics {
    @ViewBuilder
    func geography(_ detail: CreatorEngagement) -> some View {
        let countries = detail.countries?.filter(\.visible).sorted { $0.players > $1.players }
        let regions = detail.regions?.filter(\.visible).sorted { $0.players > $1.players }
        if let countries {
            section(tr("insights.countries")) {
                if countries.isEmpty { InsightNote("insights.geoEmpty") }
                InsightList(rows: countries) { row in
                    DisclosureGroup {
                        VStack(spacing: OnvoSpacing.sm) {
                            InsightFacts(rows: [
                                ("studio.insights.plays", InsightText.count(row.starts)),
                                ("studio.insights.returning", InsightText.fraction(row.returning, row.players)),
                                ("studio.insights.playtime", row.withTime > 0 ? InsightText.duration(row.seconds) : "—"),
                                ("studio.insights.withTime", InsightText.fraction(row.withTime, row.starts)),
                            ])
                        }
                        .padding(.vertical, OnvoSpacing.sm)
                        InsightNote("insights.countryTiming")
                    } label: {
                        HStack(spacing: OnvoSpacing.sm) {
                            CountryFlag(code: row.country, size: 23)?.accessibilityHidden(true)
                            InsightBar(label: OnvoCountry.byCode[row.country]?.name() ?? row.country,
                                       value: row.players, maximum: countries.first?.players ?? 0)
                        }
                    }
                    .tint(OnvoColor.textSecondary)
                }
                InsightNote("insights.geoNote")
            }
        }
        if let regions, !regions.isEmpty || countries == nil {
            section(tr("insights.regions")) {
                if regions.isEmpty { InsightNote("insights.geoEmpty") }
                ForEach(regions) { region in
                    InsightBar(label: AppLocale.current.format().localizedString(forRegionCode: region.area) ?? region.area,
                               value: region.players, maximum: regions.first?.players ?? 0)
                }
                if countries == nil { InsightNote("insights.regionOnly") }
            }
        }
    }

    @ViewBuilder
    func players(_ d: CreatorEngagement) -> some View {
        facts("insights.recentPlayers", [
            ("insights.today", InsightText.count(d.dau)),
            ("insights.trailing7", InsightText.count(d.wau)),
            ("insights.trailing30", InsightText.count(d.mau)),
            ("insights.stickiness", d.mau > 0 ? InsightText.percent(Double(d.dau) / Double(d.mau)) : "—"),
        ], note: "insights.audienceNote")
        facts("insights.backWithin", [
            ("insights.firstWeek", InsightText.fraction(d.back7, d.mature7)),
            ("insights.firstMonth", InsightText.fraction(d.back30, d.mature30)),
            ("insights.memberPlayers", InsightText.count(d.members)),
            ("insights.memberTime", d.memberSeconds > 0 ? InsightText.duration(d.memberSeconds) : "—"),
        ], note: "insights.cohortNote")
    }

    @ViewBuilder
    func devicesPanel(_ devices: [CreatorEngagement.Device]) -> some View {
        let families = [("device", "insights.devices"), ("os", "insights.os"), ("browser", "insights.browsers")]
        let eligible = devices.filter { $0.starts >= CreatorEngagement.minimumAudience }
        ForEach(families, id: \.0) { family, title in
            let rows = eligible.filter { $0.family == family }.sorted { $0.starts > $1.starts }
            if !rows.isEmpty || family == "device" && eligible.isEmpty {
                section(tr(title)) {
                    if rows.isEmpty { InsightNote("insights.geoEmpty") }
                    InsightList(rows: rows) { row in
                        InsightBar(label: deviceName(row), value: row.starts, maximum: rows.first?.starts ?? 0)
                    }
                    InsightNote("insights.deviceNote")
                }
            }
        }
    }

    private func deviceName(_ row: CreatorEngagement.Device) -> String {
        switch row.name {
        case "Mobile": tr("insights.deviceMobile")
        case "Tablet": tr("insights.deviceTablet")
        case "Desktop": tr("insights.deviceDesktop")
        default: row.name
        }
    }

    func topGames(_ games: [CreatorReport.Game], titles: [String: String]) -> some View {
        section(tr("insights.topGames")) {
            InsightList(rows: games.sorted { $0.starts > $1.starts }) { game in
                DisclosureGroup {
                    InsightFacts(rows: [
                        ("studio.store.details.players", InsightText.count(game.players)),
                        ("studio.insights.playtime", game.seconds > 0 ? InsightText.duration(game.seconds) : "—"),
                    ])
                } label: {
                    InsightRow(label: titles[game.game] ?? game.game, value: InsightText.count(game.starts) + " · " + tr("studio.insights.plays"))
                }
                .tint(OnvoColor.textSecondary)
            }
        }
    }
}
