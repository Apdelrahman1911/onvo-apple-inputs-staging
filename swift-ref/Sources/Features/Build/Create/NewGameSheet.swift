import SwiftUI

/// The three ways to begin: with files, with an agent, or with an empty page.
///
///     .sheet(isPresented: $isAdding) { NewGameSheet() }
struct NewGameSheet: View {
    @State private var title = ""
    /// Made once, so that a second try can not make a second game.
    @State private var newID: String?
    @State private var isNaming = false
    @State private var isAddingFiles = false
    @State private var isCreating = false
    @State private var problem: String?
    @State private var network = NetworkStatus.shared
    @FocusState private var isWriting: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if isAddingFiles {
            ImportSheet(.newGame).transition(.opacity)
        } else {
            choices
        }
    }

    private var choices: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("studio.new.title"))
            ScrollView {
                VStack(spacing: OnvoSpacing.md) {
                    files
                    GroupedSection(isRaised: true) {
                        ActionRow(tr("studio.new.agent"), detail: tr("studio.new.agent.body"), icon: .bot, accessory: .chevron) {
                            dismiss()
                            app.router.open(nil, in: .build)
                        }
                        if !isNaming {
                            ActionRow(tr("studio.new.empty"), detail: tr("studio.new.empty.body"), icon: .document, accessory: .chevron) {
                                withOnvoAnimation { isNaming = true }
                                isWriting = true
                            }
                        }
                    }
                    if isNaming { naming.transition(.opacity) }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
                .readableWidth()
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .interactiveDismissDisabled(isCreating)
    }

    /// The fastest way to something that can be played, so it is the largest.
    private var files: some View {
        Button { withOnvoAnimation { isAddingFiles = true } } label: {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                Icon(.upload, size: 28)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.onAction)
                    .frame(width: 60, height: 60)
                    .background(OnvoColor.action, in: RoundedRectangle.onvo(OnvoRadius.xl))
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("studio.new.files")).onvoFont(.title2).foregroundStyle(OnvoColor.text)
                    Text(tr("studio.new.files.body")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(OnvoSpacing.xl)
            .background {
                RadialGradient(colors: [OnvoColor.brandGlow, .clear], center: .topLeading, startRadius: 0, endRadius: 280)
                    .flipsForRightToLeftLayoutDirection(true)
            }
            .cardSurface(isRaised: true)
            .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
        }
        .buttonStyle(.pressable)
        .disabled(isCreating)
    }

    private var naming: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            OnvoTextField(tr("studio.brief.name"), text: $title,
                          prompt: tr("studio.new.untitled"), error: problem.map { tr($0) }, limit: GameLimits.title)
                .focused($isWriting)
                .clips($title, to: GameLimits.title)
                .submitLabel(.done)
                .disabled(isCreating)
            OnvoButton(tr(isCreating ? "studio.new.creating" : "studio.new.create"), size: .large, fullWidth: true, task: create)
                .disabled(!network.isOnline)
            if !network.isOnline { Hint(tr("studio.error.connection"), icon: .offline, tone: .warning) }
        }
        .padding(.top, OnvoSpacing.sm)
    }

    private func create() async {
        problem = nil
        isCreating = true
        defer { isCreating = false }
        let id = newID ?? GameID.new(title: title)
        newID = id
        let name = title.trimmed(to: GameLimits.title)
        let listing = GameManifest(title: name.isEmpty ? tr("studio.new.untitled") : name, category: .adventure,
                                   language: L.shared.locale.rawValue)
        do {
            let draft = try await GameSender(api: app.api).create(NewGame(listing, id: id))
            Haptics.play(.success)
            dismiss()
            app.router.open(ProjectTarget(id: draft.id))
        } catch {
            guard APIError.shown(error) != nil else { return }
            Haptics.play(.failure)
            problem = StudioProblem.textKey(for: error)
        }
    }
}

#if DEBUG
#Preview {
    let app = AppModel()
    return NewGameSheet().environment(app).environment(app.router).session(app.session)
}
#endif
