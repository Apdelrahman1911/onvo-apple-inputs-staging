import SwiftUI

/// Pins a game to the own profile with a few words, or changes them. The card on top is the one that everybody will see.
struct PinGameSheet: View {
    let game: Game
    /// What is pinned now, the newest first. Empty where nobody knows.
    var pins: [Game] = []
    @Environment(GameChoices.self) private var choices
    @Environment(Relationships.self) private var people
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var text = ""
    @State private var height: CGFloat = 360
    @State private var isBusy = false
    @State private var isPinned = false
    @State private var problem: String?
    @FocusState private var isTyping: Bool

    /// One line, as the server keeps it.
    private var note: String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    /// The one that has to go for a new pin.
    private var leaving: Game? { !isPinned && pins.count >= GamePin.limit ? pins.last : nil }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("profile.games.pin"))
            ScrollView {
                VStack(spacing: OnvoSpacing.xl) {
                    PinnedGameCard(game: game, note: note.isEmpty ? nil : note)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    OnvoTextField(tr("profile.pin.note"), text: $text, prompt: tr("profile.pin.example"),
                                  hint: leaving.map { tr("profile.pin.full", ["count": GamePin.limit, "name": GamePageText.title($0)]) },
                                  error: problem, limit: GamePin.noteLimit)
                        .focused($isTyping)
                        .submitLabel(.done)
                        .onSubmit { pin() }
                    VStack(spacing: OnvoSpacing.sm) {
                        OnvoButton(tr(isPinned ? "editProfile.saveShort" : "profile.games.pin"), icon: isPinned ? nil : .pin, size: .large, fullWidth: true,
                                   isLoading: isBusy) { pin() }
                            .disabled(note.count > GamePin.noteLimit)
                        if isPinned { OnvoButton(tr("profile.games.unpin"), kind: .plain, fullWidth: true) { unpin() }.disabled(isBusy) }
                    }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.top, OnvoSpacing.sm)
                .padding(.bottom, OnvoSpacing.lg)
                .readableWidth()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(height + 64)])
        .presentationDragIndicator(.visible)
        .onAppear {
            isPinned = choices.isPinned(game)
            text = choices.pinNote(game) ?? ""
        }
    }

    private func pin() {
        guard note.count <= GamePin.noteLimit else { return }
        let isNew = !isPinned
        send(tr(isNew ? "profile.games.pinnedToast" : "postMenu.edited")) { await choices.setPinned(true, note: note, game: game) }
    }

    private func unpin() {
        send(tr("profile.games.unpinnedToast")) { await choices.setPinned(false, game: game) }
    }

    private func send(_ done: String, _ change: @escaping () async -> (any Error)?) {
        guard !isBusy else { return }
        isBusy = true
        problem = nil
        Task {
            defer { isBusy = false }
            if let error = await change() {
                // The word filter answers with its own reason.
                problem = APIError.shown(error).flatMap { FailureText($0, isOnline: NetworkStatus.shared.isOnline).message } ?? tr("games.owner.pin.failed")
                Haptics.play(.failure)
            } else {
                Haptics.play(.success)
                app.toasts.success(done)
                people.ownProfileChanged()
                dismiss()
            }
        }
    }
}
