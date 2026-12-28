import SwiftUI

/// Makes a new game from the idea of another one, on top of whatever is open. It starts like every build chat and turns
/// into that chat with the first message. Who does not have the Creator plan sees it here first, and goes on after it.
struct RemixSheet: View {
    let game: GameTarget
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership
    /// The server knew better than the app.
    @State private var isRefused = false

    var body: some View {
        if membership.isCreator || BuildDesk.of(app).isOn && !isRefused {
            RemixChat(target: game, api: app.api) { isRefused = true }
        } else {
            MembershipView(focus: MembershipFocus(topic: .remix))
        }
    }
}

private struct RemixChat: View {
    let target: GameTarget
    let onRefused: () -> Void
    /// Only for the words and the picture. It is never kept, so the idea on the Build page stays as it was.
    @State private var model: PlanModel
    @State private var builder: BuilderModel
    @State private var game: Game?
    /// The chat that came out of it.
    @State private var chat: String?
    @State private var isBuilding = false
    @State private var isConnecting = false
    @State private var isIdeaWaiting = false
    @FocusState private var isWriting: Bool
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership
    @Environment(\.dismiss) private var dismiss

    init(target: GameTarget, api: OnvoAPI, onRefused: @escaping () -> Void) {
        self.target = target
        self.onRefused = onRefused
        _model = State(initialValue: PlanModel(api: api))
        _builder = State(initialValue: BuilderModel(api: api.builder))
        _game = State(initialValue: target.card)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let chat { BuildChatView(id: chat).transition(.opacity) } else { start }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label(tr("common.close"), onvo: .close) }.tint(OnvoColor.text)
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(OnvoColor.canvas)
        .interactiveDismissDisabled(isBuilding)
        .task {
            guard game == nil else { return }
            game = try? await app.api.games.card(target.id)
        }
        .sheet(isPresented: $isConnecting, onDismiss: goOn) { BuilderSheet(model: builder, isIdeaWaiting: isIdeaWaiting) }
    }

    // MARK: Before the first message

    private var start: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.xl) {
                CoverImage(game?.cover, title: title, ratio: .square, radius: 34)
                    .frame(width: 148)
                    .shadow(color: .black.opacity(0.22), radius: 26, y: 14)
                    .accessibilityHidden(true)
                VStack(spacing: 6) {
                    Text(verbatim: title).onvoFont(.title).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
                    Text(tr("studio.create.remix.note")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.top, 36)
            .frame(maxWidth: .infinity)
            .readableWidth()
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: OnvoSpacing.md) {
            VStack(spacing: OnvoSpacing.sm) {
                ChipRow {
                    ForEach(["harder", "friends", "look", "sound"], id: \.self) { next in
                        Chip(tr("build.next." + next), isOn: model.plan.idea == tr("build.next." + next)) {
                            Haptics.play(.select)
                            model.type(tr("build.next." + next))
                        }
                    }
                }
                IdeaCard(model: model, isWriting: $isWriting, onGame: nil, onBuild: build)
                    .padding(.horizontal, OnvoSpacing.md)
            }
            .padding(.bottom, OnvoSpacing.sm)
            .readableWidth()
        }
        .background(OnvoColor.canvas)
        .navigationTitle(tr("games.remix"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: String { game.map(GamePageText.title) ?? "" }

    private func build() async {
        guard !isBuilding else { return }
        isWriting = false
        isBuilding = true
        defer { isBuilding = false }
        let desk = BuildDesk.of(app)
        if !desk.isOn { await desk.load(again: true) }
        guard desk.isOn else {
            if desk.needsCreator(membership) { return onRefused() }
            Haptics.play(.failure)
            if desk.access == .off { app.toasts.error(tr("build.closed")) } else { app.toasts.failure(desk.problem ?? .transport(URLError(.notConnectedToInternet))) }
            return
        }
        do {
            let reference = GamePlan.Reference(id: target.id, title: game.map(GamePageText.title), cover: game?.cover, creator: game?.creator)
            let session = try await desk.start(model.plan.idea, picture: model.picture, basedOn: reference)
            withOnvoAnimation { chat = session.id }
        } catch let error as APIError where error.needsBuilder {
            isIdeaWaiting = true
            isConnecting = true
        } catch {
            if desk.needsCreator(membership, after: error) { return onRefused() }
            Haptics.play(.failure)
            app.toasts.failure(error)
        }
    }

    private func goOn() {
        defer { isIdeaWaiting = false }
        guard isIdeaWaiting, builder.isConnected else { return }
        Task { await build() }
    }
}
