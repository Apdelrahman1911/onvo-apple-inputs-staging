import SwiftUI
import UniformTypeIdentifiers

/// Turns game files into a private build. Nothing is shared or published here.
///
///     .sheet(isPresented: $adds) { ImportSheet(.project(draft)) { build in … } }
struct ImportSheet: View {
    enum Target {
        /// For a file from outside: a new game, or one of the projects.
        case choose
        case newGame
        /// `save` stores unsaved edits before the upload.
        case project(GameDraft, save: (() async throws -> GameDraft)? = nil)
    }

    private let target: Target
    private let file: URL?
    private let title: String
    private let onDone: ((GameBuild) -> Void)?
    @Environment(AppModel.self) private var app

    /// - Parameters:
    ///   - file: is read right away.
    ///   - onDone: runs with the finished build. Without it the project opens.
    init(_ target: Target, file: URL? = nil, title: String = "", onDone: ((GameBuild) -> Void)? = nil) {
        self.target = target
        self.file = file
        self.title = title
        self.onDone = onDone
    }

    var body: some View { ImportSteps(target: target, file: file, title: title, api: app.api, onDone: onDone) }
}

private struct ImportSteps: View {
    let canChoose: Bool
    let file: URL?
    let onDone: ((GameBuild) -> Void)?
    @State private var model: ImportModel
    @State private var isPicking = false
    @State private var picksFolder = false
    @State private var isTargeted = false
    @State private var isAskingToStop = false
    @State private var isChoosingProject = false
    @State private var network = NetworkStatus.shared
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(target: ImportSheet.Target, file: URL?, title: String, api: OnvoAPI, onDone: ((GameBuild) -> Void)?) {
        self.file = file
        self.onDone = onDone
        switch target {
        case .choose:
            canChoose = true
            _model = State(initialValue: ImportModel(target: .newGame, title: title, api: api))
        case .newGame:
            canChoose = false
            _model = State(initialValue: ImportModel(target: .newGame, title: title, api: api))
        case .project(let project, let save):
            canChoose = false
            _model = State(initialValue: ImportModel(target: .project(project), api: api, save: save))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("studio.upload.intro"), onClose: close)
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                    ImportStage(model: model, isTargeted: isTargeted) { folder in
                        picksFolder = folder
                        isPicking = true
                    }
                    if model.game != nil, !model.isBusy {
                        details.transition(.opacity)
                    } else if model.game == nil {
                        help
                    }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .bottomActionBar(isVisible: model.game != nil) { bar }
        .presentationDetents([.large])
        .guardsDismissal(model.isBusy) { isAskingToStop = true }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: picksFolder ? [.folder] : GameFiles.fileTypes) { result in
            // Closing the picker is not a failure and does not come here.
            if let url = try? result.get() { model.read(url) } else { model.refuse() }
        }
        .onDrop(of: GameFiles.dropTypes, isTargeted: $isTargeted, perform: drop)
        .sheet(isPresented: $isChoosingProject) {
            ProjectChoice(api: app.api) { model.target = .project($0) }
        }
        .confirmationDialog(tr("studio.upload.cancel.title"), isPresented: $isAskingToStop, titleVisibility: .visible) {
            Button(tr("studio.upload.cancel.confirm"), role: .destructive) { model.stop() }
            Button(tr("studio.upload.cancel.keep"), role: .cancel) {}
        } message: {
            Text(tr("studio.upload.cancel.body"))
        }
        .onvoAnimation(value: model.files)
        .onvoAnimation(value: model.work)
        .onvoAnimation(value: model.isResting)
        .task { if let file, model.files == .none { model.read(file) } }
        .task { await model.prepare() }
        .onChange(of: network.isOnline) { _, isOnline in if isOnline { model.goOn() } }
        .onChange(of: scenePhase) { _, phase in if phase == .active { model.cameBack() } }
        // A locked phone stops the upload until somebody comes back. Waiting needs no light.
        .onChange(of: model.work == .delivering && !model.isResting) { _, isOn in ScreenAwake.set(.upload, isOn) }
        .onChange(of: model.done) { _, done in if let done { finish(done) } }
        .onChange(of: model.problem) { _, problem in
            if problem != nil { Haptics.play(.failure) }
        }
        // Signing out closes every sheet. What is still on its way belongs to the old account.
        .onDisappear {
            if model.done == nil { model.stop() }
            ScreenAwake.set(.upload, false)
        }
    }

    // MARK: Parts

    private var name: Binding<String> { Binding(get: { model.title }, set: { model.rename($0) }) }

    @ViewBuilder
    private var details: some View {
        if canChoose {
            targetChoice
        } else if case .project(let project) = model.target {
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                Text(tr("studio.upload.target")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                ProjectLine(project: project).padding(OnvoSpacing.md).cardSurface(radius: OnvoRadius.xxl, isRaised: true)
            }
        }
        if model.isNew {
            OnvoTextField(tr("studio.brief.name"), text: name,
                          prompt: tr("studio.new.untitled"), limit: GameLimits.title)
                .submitLabel(.done)
                .clips(name, to: GameLimits.title)
        }
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            Icon(.lock, size: 20).foregroundStyle(OnvoColor.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("studio.upload.private")).onvoFont(.label).foregroundStyle(OnvoColor.text)
                Text(tr("studio.upload.private.body")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var targetChoice: some View {
        GroupedSection(tr("studio.upload.target"), isRaised: true) {
            ActionRow(tr("studio.upload.target.new"), icon: .plusCircle, accessory: model.isNew ? .check : .none) {
                Haptics.play(.select)
                withOnvoAnimation(OnvoMotion.control) { model.target = .newGame }
            }
            if case .project(let project) = model.target {
                Button { isChoosingProject = true } label: {
                    ProjectLine(project: project, isChosen: true)
                        .padding(.horizontal, OnvoSpacing.lg)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.row)
                .accessibilityAddTraits(.isSelected)
            } else {
                ActionRow(tr("studio.list.title"), icon: .hammer, accessory: .chevron) { isChoosingProject = true }
            }
        }
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("studio.upload.help")).onvoFont(.headline).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
            Text(tr("studio.upload.help.body", ["size": ImportText.limit(model.limits)])).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var bar: some View {
        VStack(spacing: OnvoSpacing.sm) {
            if model.isBusy {
                if model.isResting {
                    OnvoButton(tr("studio.upload.continue"), icon: .refresh, kind: .glassAction, size: .large, fullWidth: true) { model.goOn() }
                        .transition(.opacity)
                }
                OnvoButton(tr("studio.upload.cancel.confirm"), kind: .glass, size: .large, fullWidth: true) { isAskingToStop = true }
            } else {
                if let problem = model.problem {
                    Hint(tr(problem, ["size": ImportText.limit(model.limits)]), icon: .alert, tone: .danger).transition(.opacity)
                } else if !network.isOnline {
                    Hint(tr("studio.error.connection"), icon: .offline, tone: .warning)
                }
                OnvoButton(tr(action), icon: .upload, kind: .glassAction, size: .large, fullWidth: true) { model.send() }
                    .disabled(!network.isOnline)
            }
        }
    }

    private var action: String {
        if model.isNew { return "studio.upload.actionCreate" }
        return model.save == nil ? "studio.upload.action" : "studio.upload.actionSave"
    }

    // MARK: Actions

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        guard !model.isBusy, let provider = providers.first else { return false }
        Task {
            if let copy = await GameFiles.copy(of: provider) { model.read(copy) } else { model.refuse() }
        }
        return true
    }

    private func close() {
        if model.isBusy { isAskingToStop = true } else { dismiss() }
    }

    private func finish(_ done: GameDelivery.Done) {
        Haptics.play(.success)
        app.toasts.success(tr(done.wasFound ? "studio.upload.arrived" : "studio.upload.done", ["version": done.build.version]))
        dismiss()
        if let onDone { return onDone(done.build) }
        app.router.open(ProjectTarget(id: done.build.game))
    }
}

#if DEBUG
#Preview("New game") {
    let app = AppModel()
    return ImportSheet(.newGame).environment(app).environment(app.router).session(app.session)
}
#Preview("Arabic, large") {
    let app = AppModel()
    return ImportSheet(.choose).environment(app).environment(app.router).session(app.session)
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
