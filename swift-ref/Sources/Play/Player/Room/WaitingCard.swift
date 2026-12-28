import SwiftUI
import OnvoPlay

/// What a state of waiting says.
@MainActor
struct WaitText {
    let title: String
    let detail: String?

    init(_ entry: RoomEntryState) {
        switch entry {
        case .idle, .entering(creating: false): self.init(title: tr("player.wait.joining"))
        case .entering: self.init(title: tr("player.wait.creating"))
        case .waiting(let wait): self.init(wait)
        }
    }

    private init(title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    init(_ wait: RoomWait) {
        switch wait {
        case .queue(let position):
            self.init(title: tr("player.wait.queue", ["position": position]), detail: tr("player.wait.queueBody"))
        case .approval:
            self.init(title: tr("player.wait.approval"), detail: tr("player.wait.approvalBody"))
        case .capacity:
            self.init(title: tr("player.wait.capacity"), detail: tr("player.wait.capacityBody"))
        }
    }
}

/// The words of a wait with its countdown, on the launch screen and in the sheet.
struct WaitStatus: View {
    let wait: RoomWait

    var body: some View {
        let text = WaitText(wait)
        VStack(spacing: 6) {
            Text(text.title).onvoFont(.headline).foregroundStyle(OnvoColor.accent)
            if let detail = text.detail {
                Text(detail).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            if case .approval(let expiresAt) = wait {
                CountedLine(text: tr("player.wait.expires"), deadline: expiresAt)
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Replaces the form while the room decides. Closing the sheet does not cancel anything.
struct WaitingCard: View {
    let session: PlaySession

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            LaunchProgress(value: nil).frame(width: 120)
            if case .waiting(let wait) = session.entry {
                WaitStatus(wait: wait)
            } else {
                Text(WaitText(session.entry).title).onvoFont(.headline).foregroundStyle(OnvoColor.text)
            }
            Text(tr("player.wait.keepPlaying"))
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textTertiary)
                .multilineTextAlignment(.center)
            OnvoButton(tr("player.wait.cancel"), kind: .secondary) { session.cancelEntry() }
        }
        .frame(maxWidth: .infinity)
        .padding(OnvoSpacing.xl)
        .cardSurface(isRaised: true)
    }
}
