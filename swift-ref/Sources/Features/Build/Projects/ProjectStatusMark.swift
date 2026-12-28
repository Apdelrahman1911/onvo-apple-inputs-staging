import SwiftUI

/// Where a game stands: draft, live by link, in the Store, and whether something newer waits.
struct ProjectStatusMark: View {
    let status: Project.Status
    var isOnArt = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        switch status {
        case .store(_, let behind), .link(_, let behind): live(behind)
        case .inReview: StatusChip(.inReview, isOnArt: isOnArt)
        case .approved: StatusChip(.approved, isOnArt: isOnArt)
        case .changesRequested: StatusChip(.changesRequested, isOnArt: isOnArt)
        case .draft: StatusChip(.draft, isOnArt: isOnArt)
        }
    }

    private func live(_ behind: Bool) -> some View {
        HStack(spacing: 5) {
            // Something newer waits: the dot stands still.
            if behind {
                Circle().fill(isOnArt ? OnvoColor.lemon : OnvoColor.ring).frame(width: 7, height: 7)
            } else {
                LiveDot(color: isOnArt ? OnvoColor.lemon : OnvoColor.ring)
            }
            Text(StudioText.status(status))
                .onvoLabelFont(.caption, weight: .semibold)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
        }
        .foregroundStyle(isOnArt ? .white : OnvoColor.accent)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(minHeight: 26)
        .background(isOnArt ? AnyShapeStyle(.black.opacity(0.62)) : AnyShapeStyle(OnvoColor.accentSoft), in: Capsule())
        .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
