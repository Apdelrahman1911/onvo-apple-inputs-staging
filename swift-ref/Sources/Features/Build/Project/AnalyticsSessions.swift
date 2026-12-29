import Charts
import SwiftUI

extension ProjectAnalytics {
    @ViewBuilder
    func sessions(_ d: CreatorEngagement) -> some View {
        if !d.hourly.isEmpty {
            section(tr("insights.hourly")) { HourChart(rows: d.hourly) }
        }
        let average = d.withTime > 0 ? Int((Double(d.activeSeconds) / Double(d.withTime)).rounded()) : 0
        facts("insights.sessionQuality", [
            ("insights.readySessions", InsightText.count(d.sessions)),
            ("insights.withTime", InsightText.fraction(d.withTime, d.sessions)),
            ("insights.meaningful", InsightText.fraction(d.meaningful, d.sessions)),
            ("insights.recordedAverage", d.withTime > 0 ? InsightText.duration(average) : "—"),
            ("insights.sameDay", InsightText.fraction(d.replayers, d.players)),
        ], note: "insights.sessionNote")
        facts("insights.activeRange", [
            ("insights.medianActive", d.withTime > 0 ? InsightText.duration(d.activeP50Seconds) : "—"),
            ("insights.p90Active", d.withTime > 0 ? InsightText.duration(d.activeP90Seconds) : "—"),
            ("insights.minutePeak", d.peakMinutePlayers > 0 ? InsightText.count(d.peakMinutePlayers) : "—"),
            ("insights.minutePeakTime", d.peakMinutePlayers > 0 ? InsightText.utc(d.peakMinuteAt) : "—"),
        ], note: "insights.peakNote")
        if let storage = d.storage, storage.read == 0 && storage.wrote == 0 {
            emptyBreakdown("insights.storageUse", "insights.noSaves")
        } else if let storage = d.storage {
            facts("insights.storageUse", [
                ("insights.saveRead", InsightText.count(storage.read)),
                ("insights.saveWrote", InsightText.count(storage.wrote)),
                ("insights.saveBoth", InsightText.count(storage.both)),
            ], note: "insights.saveNote")
        }
    }

    @ViewBuilder
    func engagement(_ d: CreatorEngagement, singleGame: Bool) -> some View {
        if let rooms = d.rooms { multiplayer(rooms) }
        facts("insights.launchHealth", [
            ("insights.attempts", InsightText.count(d.attempted)),
            ("insights.ready", InsightText.fraction(d.ready, d.attempted)),
            ("insights.failed", InsightText.count(d.failed)),
            ("insights.cancelled", InsightText.count(d.cancelled)),
            ("insights.unresolved", InsightText.count(d.unresolved)),
        ], note: "insights.launchNote")
        facts("insights.loadSpeed", [
            ("insights.timed", InsightText.fraction(d.timed, d.sessions)),
            ("insights.readyMedian", d.timed > 0 ? InsightText.millis(d.readyP50Ms) : "—"),
            ("insights.readyP95", d.timed > 0 ? InsightText.millis(d.readyP95Ms) : "—"),
            ("insights.within2", InsightText.fraction(d.within2s, d.timed)),
            ("insights.within5", InsightText.fraction(d.within5s, d.timed)),
            ("insights.within10", InsightText.fraction(d.within10s, d.timed)),
        ], note: "insights.loadNote")
        if let p = d.performance {
            if p.samples > 0 { performance(p) }
            else { emptyBreakdown("insights.sampleTiming", "insights.noPerformance") }
        }
        if singleGame, let levels = d.milestones {
            if levels.isEmpty { emptyBreakdown("insights.progress", "insights.noLevels") }
            else { milestones(levels) }
        }
        facts("insights.sessionErrors", [
            ("insights.network", InsightText.count(d.network)),
            ("insights.archive", InsightText.count(d.archive)),
            ("insights.runtime", InsightText.count(d.runtime)),
            ("insights.timeout", InsightText.count(d.timeout)),
        ])
        let unknown = max(0, d.sessions - d.web - d.ios - d.android - d.desktop)
        section(tr("insights.platform")) {
            InsightRow(label: tr("insights.web"), value: InsightText.count(d.web))
            InsightRow(label: "iOS", value: InsightText.count(d.ios))
            InsightRow(label: "Android", value: InsightText.count(d.android))
            InsightRow(label: tr("insights.desktop"), value: InsightText.count(d.desktop))
            InsightRow(label: tr("insights.unattributed"), value: InsightText.count(unknown))
        }
    }

    @ViewBuilder
    private func multiplayer(_ r: CreatorEngagement.Rooms) -> some View {
        if r.created + r.switches + r.closed + r.joins + r.leaves + r.reconnects + r.spectators > 0 {
            facts("insights.roomHealth", [
                ("insights.hosted", InsightText.count(r.created)),
                ("insights.switched", InsightText.count(r.switches)),
                ("insights.reachedTwo", InsightText.fraction(r.secondPlayer, r.created + r.switches)),
                ("insights.secondPlayer", InsightText.millis(r.secondPlayerMs, samples: r.secondPlayer)),
                ("insights.roomTime", InsightText.duration(r.playerSeconds)),
            ], note: "insights.roomNote")
            facts("insights.roomReliability", [
                ("insights.roomJoins", InsightText.count(r.joins)),
                ("insights.roomSpectators", InsightText.count(r.spectators)),
                ("insights.roomLeaves", InsightText.count(r.leaves)),
                ("insights.roomWaits", InsightText.count(r.approvalWaits)),
                ("insights.roomApproval", InsightText.millis(r.approvalWaitMs, samples: r.approvalWaits)),
                ("insights.roomReconnect", InsightText.count(r.reconnects)),
                ("insights.roomRecovered", InsightText.count(r.recovered)),
                ("insights.roomRecovery", InsightText.millis(r.recoveryMs, samples: r.recovered)),
                ("insights.roomClose", InsightText.count(r.closed)),
            ])
        } else {
            emptyBreakdown("insights.roomHealth", "insights.noRooms")
        }
    }

    @ViewBuilder
    private func performance(_ p: CreatorEngagement.Performance) -> some View {
        facts("insights.sampleTiming", [
            ("insights.sampleCount", InsightText.count(p.samples)),
            ("insights.sampleDownload", InsightText.millis(p.downloadMs, samples: p.samples)),
            ("insights.sampleVerify", InsightText.millis(p.verifyMs, samples: p.samples)),
            ("insights.sampleMount", InsightText.millis(p.mountMs, samples: p.samples)),
            ("insights.sampleArchive", OnvoFormat.bytes(p.archiveBytes / p.samples)),
        ], note: "insights.sampleNote")
        if p.frameSamples > 0 || p.taskSamples > 0 {
            facts("insights.sampleHealth", [
                ("insights.sampleFrames", InsightText.fraction(p.slowFrames, p.frameSamples)),
                ("insights.sampleTasks", InsightText.fraction(p.slowTasks, p.taskSamples)),
            ], note: "insights.sampleHealthNote")
        }
    }
}

private struct HourChart: View {
    let rows: [CreatorEngagement.Hour]
    @State private var selected: Int?

    var body: some View {
        // Numeric chart selections can land between the UTC hour marks.
        let hour = selected.flatMap { value in
            rows.min { abs($0.at - value) < abs($1.at - value) }
        } ?? rows.last
        Chart(rows) { row in
            BarMark(x: .value("UTC", row.at), y: .value(tr("studio.store.details.players"), row.players))
                .foregroundStyle(row.at == hour?.at ? OnvoColor.ring : OnvoColor.ring.opacity(0.55))
                .cornerRadius(3)
                .accessibilityLabel(InsightText.utc(row.at) + " UTC")
                .accessibilityValue(InsightText.count(row.players))
        }
        .chartXSelection(value: $selected)
        .chartXAxis(.hidden)
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
        .frame(height: 124)
        if let hour {
            InsightRow(label: InsightText.utc(hour.at) + " UTC", value: InsightText.count(hour.players) + " · " + tr("studio.store.details.players"))
            InsightFacts(rows: [
                ("insights.attempts", InsightText.count(hour.attempts)),
                ("insights.errors", InsightText.count(hour.errors)),
            ])
        }
    }
}
