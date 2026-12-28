import SwiftUI

/// What changes in numbers. The room limits are those of `room-policy.ts` on the server.
struct PlanComparison: View {
    let isRaised: Bool
    @Environment(MembershipStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Row: Identifiable {
        let title: String
        /// Nil stands for "not included".
        let free: String?
        let plus: String?
        var id: String { title }
    }

    private var rows: [Row] {
        let yes = tr("membership.compare.included")
        var rows = [
            Row(title: tr("membership.compare.voice"), free: nil, plus: yes),
            Row(title: tr("membership.compare.time"), free: tr("membership.compare.hours"), plus: tr("membership.compare.noLimit")),
            Row(title: tr("membership.compare.rooms"), free: OnvoFormat.grouped(2), plus: OnvoFormat.grouped(8)),
        ]
        if store.isGuest || store.status.value?.storyLimit != nil {
            rows += [Row(title: tr("membership.compare.stories"), free: OnvoFormat.grouped(1), plus: OnvoFormat.grouped(20)),
                     Row(title: tr("membership.compare.days"), free: tr("membership.compare.day"), plus: tr("membership.compare.threeDays"))]
        }
        return rows + [Row(title: tr("membership.compare.badge"), free: nil, plus: yes)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("membership.compare.title"))
            VStack(spacing: 0) {
                line(Text(verbatim: ""), Text(tr("membership.plan.free")), Text(tr("membership.plan.plus"))).accessibilityHidden(true)
                ForEach(rows) { row in
                    Hairline()
                    line(Text(row.title), value(row.free), value(row.plus))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(row.title)
                        .accessibilityValue(spoken(row))
                }
            }
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.vertical, 6)
            .cardSurface(isRaised: isRaised)
        }
    }

    private func line(_ title: Text, _ free: some View, _ plus: some View) -> some View {
        let width: CGFloat = typeSize.isAccessibilitySize ? 104 : 82
        return HStack(spacing: OnvoSpacing.sm) {
            title.onvoFont(.callout).foregroundStyle(OnvoColor.text).frame(maxWidth: .infinity, alignment: .leading)
            free.onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).frame(width: width)
            plus.onvoFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.text).frame(width: width)
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 13)
    }

    @ViewBuilder
    private func value(_ text: String?) -> some View {
        if let text {
            if text == tr("membership.compare.included") { Icon(.check, size: 20) } else { Text(text) }
        } else {
            Capsule().fill(OnvoColor.textTertiary).frame(width: 12, height: 2)
        }
    }

    private func spoken(_ row: Row) -> String {
        let none = tr("membership.compare.notIncluded")
        return tr("membership.plan.free") + ": " + (row.free ?? none) + ". " + tr("membership.plan.plus") + ": " + (row.plus ?? none)
    }
}
