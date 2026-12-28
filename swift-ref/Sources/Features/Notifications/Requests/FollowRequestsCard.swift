import SwiftUI

/// The newest follow requests inside another page: one or two to answer on the spot, more as
/// one line that opens the full list. Takes no room when there are none.
struct FollowRequestsCard: View {
    let requests: FollowRequestsModel
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let people = requests.list.items
        let total = max(people.count, model.status?.counts.pendingFollowRequests ?? 0)
        if people.count == total, people.count <= 2 {
            ForEach(people) { FollowRequestRow(person: $0, requests: requests) }
        } else if let first = people.first {
            Button { router.open(Route.followRequests) } label: { summary(people, first: first, total: total) }
                .buttonStyle(.pressable)
        }
    }

    private func summary(_ people: [Author], first: Author, total: Int) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            if !textSize.isAccessibilitySize {
                AvatarStack(people, max: 3, size: 36, border: OnvoColor.card).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("privacy.requests")).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                Text(total > 1 ? tr("alerts.requests.more", count: total - 1, ["name": first.name])
                               : tr("alerts.requests.from", ["name": first.name]))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
        }
        .padding(.vertical, OnvoSpacing.md)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
