import SwiftUI

/// The one way to say that something needs a plan. A tap opens the plans on top, so the person
/// comes back to exactly this place.
///
///     PlusLock(topic: .messages)                   a card in place of the locked content
///     PlusLock(topic: .voice, size: .mark)         a small mark at the end of a row
///
/// Show it before the tap, never after a failed action, and only while `hasPlus` is false.
struct PlusLock: View {
    enum Size { case card, mark }

    let topic: MembershipFocus.Topic
    var size: Size = .card
    @State private var showsPlans = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button { showsPlans = true } label: {
            switch size {
            case .card: card
            case .mark: mark
            }
        }
        .buttonStyle(.pressable)
        .opacity(isEnabled ? 1 : 0.42)
        .accessibilityLabel([title, tr("membership.locked.hint")].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(tr("membership.action.explorePlus"))
        .plansSheet(isPresented: $showsPlans, focus: MembershipFocus(plan: .plus, topic: topic))
    }

    private var title: String? { PlanBenefit(topic)?.title }

    private var card: some View {
        HStack(spacing: OnvoSpacing.md) {
            BadgeSeal(.plus, size: 34).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let title { Text(title).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text) }
                Text(tr("membership.locked.hint")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
        }
        .padding(14)
        .frame(minHeight: 64)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
        .contentShape(RoundedRectangle.onvo(OnvoRadius.xl))
    }

    private var mark: some View {
        HStack(spacing: 5) {
            BadgeSeal(.plus, size: 16).accessibilityHidden(true)
            Text(tr("membership.plan.plus")).onvoLabelFont(.caption, weight: .semibold).foregroundStyle(OnvoColor.text)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(OnvoColor.fill, in: Capsule())
        .touchHeight(from: 28)
    }
}

extension View {
    /// Opens the plans over this view. A guest signs in first and then sees them.
    func plansSheet(isPresented: Binding<Bool>, focus: MembershipFocus) -> some View {
        modifier(PlansSheet(isPresented: isPresented, focus: focus))
    }
}

private struct PlansSheet: ViewModifier {
    @Binding var isPresented: Bool
    let focus: MembershipFocus
    @Environment(AppRouter.self) private var router
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { _, wants in
                guard wants else { return isShown = false }
                if router.isMember() {
                    isShown = true
                } else {
                    isPresented = false
                    router.asMember(.plans) { [router, focus] in router.present(.membership(focus)) }
                }
            }
            .sheet(isPresented: $isShown, onDismiss: { isPresented = false }) { MembershipView(focus: focus) }
    }
}
