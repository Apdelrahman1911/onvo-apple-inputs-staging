import SwiftUI

extension ProjectAnalytics {
    @ViewBuilder
    func discovery(_ d: CreatorEngagement) -> some View {
        facts("insights.coverJourney", [
            ("insights.qualified", InsightText.count(d.exposures)),
            ("insights.opened", InsightText.fraction(d.opened, d.exposures)),
            ("insights.converted", InsightText.fraction(d.converted, d.opened)),
        ], note: "insights.journeyNote")
        facts("insights.coverConversion", [
            ("insights.ready", InsightText.fraction(d.converted, d.exposures)),
            ("insights.noOpen", InsightText.count(max(0, d.exposures - d.opened))),
            ("insights.noStart", InsightText.count(max(0, d.opened - d.converted))),
        ], note: "insights.limits")
        if let invites = d.invites, invites.allSatisfy({ $0.sent == 0 && $0.interested == 0 && $0.joined == 0 }) {
            emptyBreakdown("insights.inviteSummary", "insights.noInvites")
        } else if let invites = d.invites {
            section(tr("insights.inviteSummary")) {
                ForEach(invites) { invite in
                    Text(verbatim: InsightText.source(invite.channel)).onvoFont(.callout, weight: .semibold)
                    InsightFacts(rows: [
                        ("insights.inviteSent", InsightText.count(invite.sent)),
                        ("insights.inviteInterest", InsightText.count(invite.interested)),
                        ("insights.inviteJoined", InsightText.count(invite.joined)),
                    ])
                }
                InsightNote("insights.inviteNote")
            }
        }
    }

    /// Campaign reach can overlap, so only additive counts are shown across campaigns.
    func campaigns(_ campaigns: [CreatorReport.Campaign]) -> some View {
        facts("insights.sponsoredPlacements", [
            ("insights.campaignsWithActivity", InsightText.count(campaigns.count)),
            ("studio.insights.impressions", InsightText.count(campaigns.reduce(0) { $0 + $1.impressions })),
            ("post.interactions", InsightText.count(campaigns.reduce(0) { $0 + $1.interactions })),
            ("insights.outboundClicks", InsightText.count(campaigns.reduce(0) { $0 + $1.visits })),
        ])
    }

    func milestones(_ levels: [CreatorEngagement.Milestone]) -> some View {
        section(tr("insights.progress")) {
            InsightList(rows: levels) { level in
                Text(tr("insights.level", ["slot": InsightText.count(level.slot)]))
                    .onvoFont(.callout, weight: .semibold)
                if level.started > 0 {
                    InsightRow(label: tr("insights.cleared"), value: InsightText.fraction(level.completed, level.started))
                    InsightRow(label: tr("insights.missed"), value: InsightText.count(level.failed))
                }
                if level.objectives > 0 {
                    InsightRow(label: tr("insights.objectives"), value: InsightText.count(level.objectives))
                }
                if level.tutorials > 0 {
                    InsightRow(label: tr("insights.tutorials"), value: InsightText.count(level.tutorials))
                }
            }
            InsightNote("insights.levelNote")
        }
    }

    @ViewBuilder
    func versions(_ versions: [CreatorReport.Version], releases: [CreatorEngagement.Release]) -> some View {
        if versions.isEmpty {
            emptyBreakdown("insights.gameVersions", "insights.noVersions")
        } else {
            section(tr("insights.gameVersions")) {
                InsightList(rows: versions) { build in
                    DisclosureGroup {
                        InsightFacts(rows: [
                            ("studio.insights.playtime", build.seconds > 0 ? InsightText.duration(build.seconds) : "—"),
                            ("studio.insights.errors", InsightText.count(build.errors)),
                        ])
                    } label: {
                        InsightRow(label: "v\(build.version)", value: InsightText.count(build.starts) + " · " + tr("studio.insights.plays"))
                    }
                    .tint(OnvoColor.textSecondary)
                }
            }
        }
        if !releases.isEmpty {
            section(tr("insights.releaseAudience")) {
                InsightList(rows: releases) { row in
                    DisclosureGroup {
                        InsightRow(label: tr("studio.insights.guests"), value: InsightText.count(row.guests))
                        InsightRow(label: tr("studio.insights.free"), value: InsightText.count(row.free))
                        InsightRow(label: "Plus", value: InsightText.count(row.plus))
                        InsightRow(label: "Creator", value: InsightText.count(row.creators))
                    } label: {
                        InsightRow(label: "v\(row.version)", value: InsightText.count(row.guests + row.free + row.plus + row.creators))
                    }
                    .tint(OnvoColor.textSecondary)
                }
                InsightNote("insights.releaseNote")
            }
        }
    }
}
