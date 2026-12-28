import SwiftUI

/// Opens a room for a game that is not in the Store, from its link.
struct HostFromLink: View {
    /// Replaces opening the form for a new room.
    var onPick: ((Game) -> Void)?

    enum Result {
        case empty, checking, invalid, solo
        /// Nobody could look the game up, which says nothing about the link.
        case failed(RoomProblem)
        case game(Game)
    }

    @Environment(AppModel.self) private var app
    @Environment(RoomBoard.self) private var board
    @State private var text = ""
    @State private var result = Result.empty

    private static let longest = 1024

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            OnvoTextField(tr("rooms.paste.label"), text: $text, hint: hint, error: problem, isLatin: true)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            PasteButton(payloadType: String.self) { strings in
                guard let first = strings.first else { return }
                Task { @MainActor in text = String(first.prefix(Self.longest)) }
            }
            .buttonBorderShape(.capsule)
            .tint(OnvoColor.text)
            if case .failed = result {
                OnvoButton(tr("rooms.retry"), kind: .secondary, size: .small) { Task { await read() } }
            }
            if case .game(let game) = result { found(game).transition(.opacity) }
        }
        .onvoAnimation(value: text.isEmpty)
        .task(id: text) { await read() }
    }

    private var hint: String? {
        if case .game = result { return nil }
        if case .checking = result { return tr("common.loading") }
        return tr("rooms.paste.hint")
    }

    private var problem: String? {
        switch result {
        case .invalid: tr("rooms.paste.invalid")
        case .solo: tr("rooms.paste.solo")
        case .failed(let problem): tr(problem == .offline ? "player.error.offline_device" : "player.error.service_unavailable")
        default: nil
        }
    }

    private func found(_ game: Game) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            RoomGameRow(game: game) { EmptyView() }.padding(.horizontal, -OnvoSpacing.page)
            OnvoButton(tr(app.isMember ? "rooms.create" : "rooms.signInToHost"), icon: .plus, fullWidth: true) { host(game) }
        }
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: true)
    }

    private func host(_ game: Game) {
        if let onPick { return onPick(game) }
        let router = app.router
        router.asMember(.host) { router.present(.createRoom(GameTarget(game))) }
    }

    private func read() async {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return result = .empty }
        guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
        guard typed.count <= Self.longest, let url = URL(string: typed), let pasted = PastedGame(url) else {
            return result = .invalid
        }
        if let room = pasted.ref.room {
            text = ""
            return app.router.present(.roomPreview(RoomTarget(id: room, game: GameTarget(id: pasted.ref.id))))
        }
        result = .checking
        do {
            let game = try await board.card(GameTarget(id: pasted.ref.id))
            guard !Task.isCancelled, typed == text.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
            result = game.isMultiplayer ? .game(game) : .solo
        } catch {
            guard !Task.isCancelled else { return }
            let problem = RoomProblem(error)
            result = problem == .gone ? .invalid : .failed(problem)
        }
    }
}
