import SwiftUI

/// An invitation on its way to one person or group: a message with the game or the room attached.
/// Nothing goes out before Send.
struct InviteMessageSheet: View {
    let recipient: Recipient
    let letter: InviteLetter
    let send: (RecipientsModel.Parcel) async -> Delivery.Refusal?

    @Environment(\.dismiss) private var dismiss
    @State private var hasCard = true
    @State private var sending: Task<Void, Never>?
    @State private var problem: Delivery.Refusal?
    @FocusState private var isWriting: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                address
                ComposerField(text: letter.words, prompt: tr("inbox.composer.placeholder"))
                    .focused($isWriting)
                    .disabled(isSending)
                if hasCard {
                    GameShareCard(ref: letter.card, source: nil, size: .post) { hasCard = false }
                        .disabled(isSending)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
                if let problem {
                    Hint(problem.text(to: recipient), icon: .alert, tone: .danger)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.md)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .composerBar(tr("inbox.list.new"), action: tr("invite.send"), isReady: parcel != nil, isBusy: isSending,
                     onCancel: { dismiss() }, onAction: go)
        .onvoAnimation(OnvoMotion.control, value: hasCard)
        .onvoAnimation(OnvoMotion.control, value: problem)
        .presentationDetents([.large])
        .task { isWriting = true }
        // Closing is always possible, and takes back what is not out yet.
        .onDisappear { sending?.cancel() }
    }

    private var isSending: Bool { sending != nil }

    /// Who gets it, as in the chat with them.
    private var address: some View {
        HStack(spacing: OnvoSpacing.md) {
            RecipientPicture(recipient: recipient, standing: nil, size: 46)
            VStack(alignment: .leading, spacing: 1) {
                RecipientName(recipient: recipient).foregroundStyle(OnvoColor.text)
                RecipientDetail(recipient: recipient)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("invite.sendTo", ["name": recipient.name]))
    }

    private var parcel: RecipientsModel.Parcel? { letter.plan.parcel(letter.words.wrappedValue, card: hasCard ? letter.card : nil) }

    private func go() {
        guard let parcel, !isSending else { return }
        isWriting = false
        problem = nil
        sending = Task {
            let refusal = await send(parcel)
            guard !Task.isCancelled else { return }
            problem = refusal
            sending = nil
            Haptics.play(problem == nil ? .success : .failure)
            guard problem == nil else { return }
            AccessibilityNotification.Announcement(tr("invite.sentTo", ["name": recipient.name])).post()
            dismiss()
        }
    }
}

extension Delivery.Refusal {
    /// What to do about it, and not only that it went wrong.
    @MainActor
    func text(to recipient: Recipient?) -> String {
        switch reason {
        case .roomClosed: tr("rooms.state.gone")
        case .rejected, .replyGone: tr("inbox.chat.rejected")
        case .notAllowed:
            if let recipient, case .person = recipient.kind { tr("invite.failed.closed", ["name": recipient.name]) } else { tr("inbox.chat.noRecipients") }
        case .other: status == 0 ? tr("invite.failed.offline") : tr("invite.failed.server", ["code": status])
        }
    }
}

/// What an invitation starts with. The words stay for the next person.
struct InviteLetter {
    let plan: SharePlan
    let card: GameRef
    let words: Binding<String>
}
