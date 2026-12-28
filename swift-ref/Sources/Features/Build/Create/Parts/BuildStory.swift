import SwiftUI

/// The three steps from an idea to friends who play it.
struct BuildStory: View {
    private static let steps: [(icon: OnvoIcon, key: String)] = [(.chat, "describe"), (.playCircle, "play"), (.link, "share")]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("membership.builder.guideLabel")).onvoFont(.title2).foregroundStyle(OnvoColor.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, OnvoSpacing.lg)
            ForEach(Self.steps, id: \.key) { step in
                HStack(alignment: .top, spacing: OnvoSpacing.lg) {
                    VStack(spacing: 6) {
                        Icon(step.icon, size: 21)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .foregroundStyle(OnvoColor.accent)
                            .frame(width: 44, height: 44)
                            .background(OnvoColor.accentSoft, in: Circle())
                        if step.key != Self.steps.last?.key {
                            Capsule().fill(OnvoColor.hairline).frame(width: 2).frame(maxHeight: .infinity)
                        }
                    }
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tr("membership.builder.\(step.key)Title")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                        Text(tr("membership.builder.\(step.key)Body")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                    }
                    .padding(.top, 9)
                    .padding(.bottom, OnvoSpacing.xl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
