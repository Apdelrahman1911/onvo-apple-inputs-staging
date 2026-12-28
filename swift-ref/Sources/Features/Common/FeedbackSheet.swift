import SwiftUI

/// Writes to whoever made a game. It arrives as a message under the name of the game, so that they can answer.
struct FeedbackSheet: View {
    let game: Game
    @State private var text = ""
    @State private var problem: String?
    @State private var isSending = false
    /// The same for another try of the same words, so that nothing arrives twice.
    @State private var attempt = UUID()
    @FocusState private var isFocused: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private static let longest = 2000

    private var isBlank: Bool { text.allSatisfy(\.isWhitespace) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("feedback.title"))
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                    HStack(spacing: OnvoSpacing.md) {
                        CoverImage(game.cover, title: name, ratio: .square, radius: OnvoRadius.lg).frame(width: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: name).onvoFont(.headline).foregroundStyle(OnvoColor.text).lineLimit(1)
                            Text(tr("feedback.text", ["name": GamePageText.creatorName(game)]))
                                .onvoFont(.meta)
                                .foregroundStyle(OnvoColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    TextField(tr("feedback.title"), text: $text,
                              prompt: Text(tr("feedback.prompt")).foregroundStyle(OnvoColor.textTertiary), axis: .vertical)
                        .onvoFont(.callout)
                        .foregroundStyle(OnvoColor.text)
                        .tint(OnvoColor.ring)
                        .lineLimit(5...12)
                        .focused($isFocused)
                        .padding(OnvoSpacing.lg)
                        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
                        .onChange(of: text) { _, new in
                            problem = nil
                            attempt = UUID()
                            if !new.fits(Self.longest) { text = new.trimmed(to: Self.longest) }
                        }
                    if let problem { Hint(problem, icon: .alert, tone: .danger).transition(.opacity) }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.vertical, OnvoSpacing.sm)
                .disabled(isSending)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .readableWidth()
        .bottomActionBar {
            OnvoButton(tr("invite.send"), size: .large, fullWidth: true, isLoading: isSending, action: send).disabled(isBlank)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isSending || !isBlank)
        .onvoAnimation(OnvoMotion.control, value: problem)
        .onAppear { isFocused = true }
    }

    private var name: String { PlayerText.title(of: game) }

    private func send() {
        isSending = true
        Task {
            defer { isSending = false }
            do {
                try await app.api.games.sendFeedback(text.trimmingCharacters(in: .whitespacesAndNewlines), about: game.id, id: attempt)
                Haptics.play(.success)
                app.toasts.success(tr("feedback.sent", ["name": GamePageText.creatorName(game)]))
                dismiss()
            } catch {
                Haptics.play(.failure)
                problem = switch (error as? APIError)?.httpStatus {
                case 403: tr("feedback.closed", ["name": GamePageText.creatorName(game)])
                case 429: tr("feedback.limit")
                default: tr("inbox.message.failed")
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    if let game = RoomSamples.game { FeedbackSheet(game: game).roomPreviewSetting() }
}
#endif
