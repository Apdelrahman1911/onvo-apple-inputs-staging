import SwiftUI
import OnvoPlay

/// What the room service is doing with a request. Closing the sheet does not end it.
struct RoomJoinStatus: View {
    let state: RoomEntryState
    let cancel: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let text = WaitText(state)
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            HStack(alignment: .center, spacing: OnvoSpacing.lg) {
                mark
                VStack(alignment: .leading, spacing: 3) {
                    Text(text.title).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                    if let detail = text.detail {
                        Text(detail).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            OnvoButton(tr("player.wait.cancel"), kind: .secondary, fullWidth: true, action: cancel)
        }
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: true)
        .accessibilityElement(children: .contain)
        .onChange(of: text.title, initial: true) { _, title in AccessibilityNotification.Announcement(title).post() }
    }

    @ViewBuilder
    private var mark: some View {
        switch state {
        case .waiting(.approval(let expiresAt)): RoomWaitRing(deadline: expiresAt)
        case .waiting(.queue): Icon(.hourglass, size: 24).dynamicTypeSize(...DynamicTypeSize.xxxLarge).foregroundStyle(OnvoColor.accent).frame(width: 56, height: 56)
        default: ProgressView().controlSize(.large).frame(width: 56, height: 56)
        }
    }
}

/// The minute in which somebody inside has to answer.
private struct RoomWaitRing: View {
    let deadline: Date
    private static let length: TimeInterval = 60

    var body: some View {
        ZStack {
            Circle().stroke(OnvoColor.fillPressed, lineWidth: 4)
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                Circle()
                    .trim(from: 0, to: min(1, max(0, deadline.timeIntervalSince(context.date) / Self.length)))
                    .stroke(OnvoColor.ring, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: context.date)
            }
            CountdownText(deadline: deadline).font(OnvoFont.font(.semibold, size: 15)).foregroundStyle(OnvoColor.text)
        }
        .frame(width: 56, height: 56)
    }
}

#if DEBUG
#Preview {
    VStack(spacing: OnvoSpacing.lg) {
        RoomJoinStatus(state: .entering(creating: false)) {}
        RoomJoinStatus(state: .waiting(.approval(expiresAt: .now.addingTimeInterval(48)))) {}
        RoomJoinStatus(state: .waiting(.queue(position: 3))) {}
        RoomJoinStatus(state: .waiting(.capacity)) {}
    }
    .padding()
}
#endif
