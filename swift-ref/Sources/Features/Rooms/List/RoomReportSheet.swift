import SwiftUI

/// Tells ONVO about a room.
struct RoomReportSheet: View {
    let game: Game
    let room: String
    let name: String

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isSending = false
    @State private var hasFailed = false
    @FocusState private var isWriting: Bool

    private var canSend: Bool { text.fits(GameLimits.reportReason) && !isSending }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(tr("games.report.room"), subtitle: "\u{2068}\(name)\u{2069}")
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    Text(tr("games.report.body")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                    field
                    HStack(alignment: .firstTextBaseline) {
                        if hasFailed { Hint(tr("games.report.failed"), icon: .alert, tone: .danger) }
                        Spacer(minLength: OnvoSpacing.sm)
                        CharacterCount(text.apiLength, limit: GameLimits.reportReason)
                    }
                    OnvoButton(tr("games.report.send"), size: .large, fullWidth: true, isLoading: isSending, action: send)
                        .disabled(!canSend)
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(OnvoColor.sheet)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isSending)
        .onAppear { isWriting = true }
    }

    private var field: some View {
        TextField(tr("games.report.body"), text: $text, prompt: Text(verbatim: ""), axis: .vertical)
            .lineLimit(4...10)
            .onvoFont(.body)
            .autoDirection(text)
            .focused($isWriting)
            .padding(OnvoSpacing.lg)
            .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
            .contentShape(Rectangle())
            .onTapGesture { isWriting = true }
    }

    private func send() {
        isSending = true
        hasFailed = false
        let api = model.api
        Task {
            do {
                do {
                    try await api.games.report(.room(room), game: game.id, reason: text)
                } catch let error as APIError where error.httpStatus == 404 {
                    // The room closed in the meantime. Its game can still answer for it.
                    try await api.games.report(.game, game: game.id, reason: text)
                }
                Haptics.play(.success)
                ToastCenter.shared.success(tr("games.report.done"))
                dismiss()
            } catch {
                Haptics.play(.failure)
                hasFailed = true
            }
            isSending = false
        }
    }
}
