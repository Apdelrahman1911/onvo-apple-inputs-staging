import SwiftUI
import OnvoPlay

/// What this plan allows, in the numbers of the service, and what Plus adds to it.
struct RoomPlanNote: View {
    let benefits: RoomBenefits?
    let showPlans: (MembershipFocus.Topic) -> Void

    var body: some View {
        if let benefits {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                VStack(alignment: .leading, spacing: 6) {
                    Hint(benefits.lifetimeSeconds.map { tr("rooms.plan.lifetime", ["time": RoomWords.lifetime($0)]) }
                        ?? tr("rooms.plan.time"), icon: .clock)
                    Hint(tr("rooms.plan.hosted", ["count": benefits.hostedRooms]), icon: .door)
                }
                if benefits.tier == "free" { offer }
            }
        }
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Text(tr("rooms.plan.headline")).onvoFont(.headline).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
            fact(.mic, "rooms.plan.voice")
            fact(.clock, "rooms.plan.time")
            fact(.door, "rooms.plan.rooms")
            OnvoButton(tr("rooms.plan.explore"), kind: .secondary, fullWidth: true) {
                showPlans(.rooms)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .background(OnvoColor.accentSoft, in: RoundedRectangle.onvo(OnvoRadius.xxl))
    }

    private func fact(_ icon: OnvoIcon, _ key: String) -> some View {
        HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            Icon(icon, size: 19).foregroundStyle(OnvoColor.accent).accessibilityHidden(true)
            Text(tr(key)).onvoFont(.callout).foregroundStyle(OnvoColor.text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
