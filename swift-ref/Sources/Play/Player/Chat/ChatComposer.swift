import SwiftUI
import OnvoPlay

/// The field below the log. It says itself why nothing can be written.
struct ChatComposer: View {
    let ui: PlayerUI
    @State private var error: String?
    @FocusState private var isFocused: Bool

    private var chat: RoomChatModel { ui.session.chat }
    private var isReady: Bool { chat.availability == .ready }
    private var isBlank: Bool { chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var left: Int { RoomChatModel.maxLength - RoomChatModel.length(of: chat.draft) }

    var body: some View {
        @Bindable var chat = chat
        VStack(alignment: .leading, spacing: 6) {
            if let hidden = hiddenPerson {
                Hint(tr("player.chat.hidePlayer") + " · " + ui.session.name(of: hidden), icon: .eyeOff)
                OnvoButton(tr("player.chat.showPlayer"), kind: .secondary, size: .small) { chat.setHidden(false, seat: hidden) }
            }
            if let error { Hint(error, icon: .alert, tone: .danger).transition(.opacity) }
            if left < 40 {
                Text(tr("player.chat.left", ["count": left]))
                    .onvoFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.textSecondary)
            }
            if let quote = chat.answering {
                ComposerNote(title: quote.senderId == ui.room?.selfID ? tr("inbox.message.you") : quote.author ?? tr("inbox.message.member"),
                             text: quote.preview) { chat.answering = nil }
            }
            HStack(alignment: .bottom, spacing: OnvoSpacing.sm) {
                GrowingTextField(text: $chat.draft, prompt: PlayerText.placeholder(chat.availability, target: chat.target),
                                 lines: 1...4, returnKey: .send(send))
                    .focused($isFocused)
                    .padding(.horizontal, OnvoSpacing.lg)
                    .padding(.vertical, 11)
                    .background(OnvoColor.fill, in: RoundedRectangle.onvo(22))
                IconButton(.arrowUp, label: tr("player.chat.send"), surface: .action, action: send)
                    .disabled(isBlank)
            }
            .disabled(!isReady)
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.sm)
        .keepsKeyboard()
        .onvoAnimation(OnvoMotion.control, value: error)
        .onvoAnimation(OnvoMotion.control, value: chat.answering)
        // Answering is writing.
        .onChange(of: chat.answering) { if $1 != nil { isFocused = true } }
        .onChange(of: chat.draft) { _, text in
            if RoomChatModel.length(of: text) > RoomChatModel.maxLength { chat.draft = RoomChatModel.clipped(text) }
        }
        .onChange(of: isFocused) { ui.isWriting = $1 }
        .onChange(of: chat.target) { error = nil }
        .onDisappear { ui.isWriting = false }
    }

    private var hiddenPerson: String? {
        guard case .direct(let seat) = chat.target, chat.hiddenSeats.contains(seat) else { return nil }
        return seat
    }

    private func send() {
        guard isReady, !isBlank else { return }
        let text = chat.draft
        let target = chat.target
        chat.draft = ""
        error = nil
        Task {
            do {
                try await chat.send(text)
            } catch {
                self.error = PlayerText.error(error, inRoom: true)
                Haptics.play(.failure)
                // The words come back, unless something new was written or the readers changed.
                if chat.draft.isEmpty, chat.target == target, error as? PlayError != .sessionChanged { chat.draft = text }
            }
        }
    }
}
