import SwiftUI

/// The first page of Build: an idea becomes a chat with the AI here, and finished files become a game.
struct CreateView: View {
    @Bindable var model: PlanModel
    let isVisible: Bool
    let topSignal: Int
    @State private var shelf: RemixShelf
    @State private var agents: AgentStatusModel
    @State private var builder: BuilderModel
    @State private var isConnecting = false
    /// An idea that goes on once the AI is connected.
    @State private var isIdeaWaiting = false
    @State private var isBuilding = false
    @State private var isUploading = false
    @State private var isPickingGame = false
    @FocusState private var isWriting: Bool
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership
    @Environment(\.scenePhase) private var scenePhase

    init(model: PlanModel, isVisible: Bool, topSignal: Int) {
        self.model = model
        self.isVisible = isVisible
        self.topSignal = topSignal
        _shelf = State(initialValue: RemixShelf(api: model.api))
        _agents = State(initialValue: AgentStatusModel(api: model.api.agents))
        _builder = State(initialValue: BuilderModel(api: model.api.builder))
    }

    private struct Visit: Equatable {
        let account: String?
        let tier: Membership?
        let isVisible: Bool
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.xxl) {
                    IdeaCard(model: model, isWriting: $isWriting, onGame: { isPickingGame = true }, onBuild: build)
                        .id("top")
                        .padding(.horizontal, OnvoSpacing.page)
                        .readableWidth()
                    if model.canRoll { ideas.transition(.opacity) }
                    if app.isMember {
                        RecentChats(desk: .of(app), board: .of(app))
                        OwnGamesRail(board: .of(app))
                    }
                    entrances.padding(.horizontal, OnvoSpacing.page).readableWidth()
                    RemixRail(shelf: shelf, chosen: model.plan.reference?.id) { game in
                        withOnvoAnimation {
                            if model.plan.reference?.id == game.id { model.removeReference() } else { model.remix(.init(GameRef(game))) }
                        }
                        withOnvoAnimation { reader.scrollTo("top", anchor: .bottom) }
                    }
                    if !canBuild { BuildStory().padding(.horizontal, OnvoSpacing.page).readableWidth() }
                }
                .padding(.top, OnvoSpacing.sm)
                .padding(.bottom, OnvoSpacing.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshes {
                await shelf.load(again: true)
                guard app.isMember else { return }
                async let chats: Void = BuildDesk.of(app).load(again: true)
                async let games: Void = ProjectBoard.of(app).refresh()
                await agents.load()
                _ = await (chats, games)
            }
            .onChange(of: topSignal) { withOnvoAnimation { reader.scrollTo("top", anchor: .bottom) } }
        }
        .background(OnvoColor.canvas)
        .task(id: isVisible) { if isVisible { await shelf.load() } }
        .task(id: Visit(account: app.status?.user.id, tier: membership.tier, isVisible: isVisible)) {
            guard isVisible else { return }
            guard app.isMember else { return agents.clear() }
            // The server may have said no before this account had the Creator plan.
            async let chats: Void = BuildDesk.of(app).load(again: membership.tier == .creator)
            async let games: Void = ProjectBoard.of(app).load()
            await agents.load()
            _ = await (chats, games)
            if canBuild { await builder.look() }
        }
        .onChange(of: app.status?.user.id) { builder.clear() }
        .onChange(of: isVisible) { _, isVisible in if !isVisible { isWriting = false } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.keepNow() }
            if phase == .active, isVisible, app.isMember { Task { await agents.load() } }
        }
        .sheet(isPresented: $isConnecting, onDismiss: goOn) { BuilderSheet(model: builder, isIdeaWaiting: isIdeaWaiting) }
        .sheet(isPresented: $isUploading) { ImportSheet(.newGame) }
        .sheet(isPresented: $isPickingGame) {
            GamePicker(tr("studio.create.remix.title"), prompt: tr("studio.create.reference.search"), allowsRooms: false) { game in
                isPickingGame = false
                if !model.remix(.init(game)) { app.toasts.error(tr("studio.create.reference.missing")) }
            }
        }
    }

    private var canBuild: Bool { app.isMember && BuildDesk.of(app).isOn }

    /// The idea always goes into a chat with the AI. What that needs comes first: an account, the
    /// Creator plan and a connected AI. The idea stays in its field until then.
    private func build() async {
        guard !isBuilding else { return }
        isWriting = false
        guard app.isMember else { return app.router.asMember(.build) { Task { await build() } } }
        isBuilding = true
        defer { isBuilding = false }
        let desk = BuildDesk.of(app), plan = model.plan
        let reference = model.referenceState == .missing ? nil : plan.reference
        if !desk.isOn { await desk.load(again: true) }
        guard desk.isOn else { return explain(desk) }
        do {
            let session = try await desk.start(plan.idea, picture: model.picture, basedOn: reference)
            // The words live on in the chat now.
            model.startOver()
            app.router.open(.buildChat(id: session.id))
        } catch let error as APIError where error.needsBuilder {
            isIdeaWaiting = true
            isConnecting = true
        } catch {
            explain(desk, error)
        }
    }

    private func goOn() {
        defer { isIdeaWaiting = false }
        guard isIdeaWaiting, builder.isConnected else { return }
        Task { await build() }
    }

    /// The idea waits in its field, whatever comes now.
    private func explain(_ desk: BuildDesk, _ error: Error? = nil) {
        if desk.needsCreator(membership, after: error) { return app.router.present(.membership(MembershipFocus(topic: .builder))) }
        Haptics.play(.failure)
        if let error { app.toasts.failure(error) } else if desk.access == .off { app.toasts.error(tr("build.closed")) } else {
            app.toasts.failure(desk.problem ?? .transport(URLError(.notConnectedToInternet)))
        }
    }

    // MARK: Parts

    private var ideas: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            Text(tr("studio.create.idea")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                .padding(.horizontal, OnvoSpacing.page)
            ChipRow {
                ForEach(IdeaPreset.allCases) { idea in
                    Chip(tr(idea.titleKey), isOn: model.preset == idea) {
                        Haptics.play(.select)
                        withOnvoAnimation { model.choose(idea) }
                    }
                }
            }
        }
        .frame(maxWidth: OnvoSize.readable + 2 * OnvoSpacing.page)
        .frame(maxWidth: .infinity)
        // Belongs to the card above.
        .padding(.top, -OnvoSpacing.lg)
    }

    private var entrances: some View {
        GroupedSection {
            ActionRow(tr("studio.create.upload"), detail: tr("studio.upload.kinds"), icon: .upload, accessory: .chevron) {
                app.router.asMember(.build) { isUploading = true }
            }
            if canBuild, let machine = builder.machine {
                ActionRow(tr("build.connect.row"),
                          detail: machine.connected ? tr("build.connect.with", ["name": machine.name]) : tr("build.connect.none"),
                          icon: .computer, accessory: .chevron) { isConnecting = true }
            }
            AgentStatusRow(model: agents) {
                app.router.asMember(.build) { app.router.open(Route.settings(.agents)) }
            }
        }
    }
}

#if DEBUG
private struct CreatePreview: View {
    @State private var app = AppModel()
    var body: some View {
        CreateView(model: PlanModel(api: app.api, store: PlanStore(directory: FileManager.default.temporaryDirectory)),
                   isVisible: true, topSignal: 0)
            .environment(app).environment(app.router).session(app.session)
    }
}
#Preview("Create") { CreatePreview() }
#Preview("Arabic") { CreatePreview().environment(\.layoutDirection, .rightToLeft) }
#Preview("Large text") { CreatePreview().environment(\.dynamicTypeSize, .accessibility3) }
#endif
