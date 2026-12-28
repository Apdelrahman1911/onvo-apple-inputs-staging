import SwiftUI

/// Everything that opens above a project page.
enum ProjectSheet: Identifiable, Hashable {
    case details(ListingLanguage?), artwork, players, display
    case files, history, version(Int), release(Release), publish, preview, code, conflict, agent

    var id: Self { self }
}

/// What the parts of the page share: the model, the way to a sheet, and whether writing is possible.
@MainActor
struct ProjectDesk {
    let model: ProjectModel
    let isOnline: Bool
    let open: (ProjectSheet) -> Void

    /// One thing at a time, and nothing without a connection.
    var canWrite: Bool { isOnline && model.work == nil }

    /// Where an issue of the review is repaired.
    func repair(_ issue: GameReview.Issue) { open(Self.place(of: issue)) }

    static func place(of issue: GameReview.Issue) -> ProjectSheet {
        switch issue.field {
        case "cover": .artwork
        case "bundle", "archive": .files
        default: .details(issue.language.flatMap(ListingLanguage.init))
        }
    }
}

struct ProjectSheetContent: View {
    let sheet: ProjectSheet
    let model: ProjectModel
    /// Puts another sheet in the place of this one.
    let open: (ProjectSheet) -> Void

    var body: some View {
        switch sheet {
        case .details(let language): DetailsEditor(model: model, language: language)
        case .artwork: ArtworkEditor(model: model)
        case .players: PlayersEditor(model: model)
        case .display: DisplayEditor(model: model)
        case .files:
            if let project = model.project {
                ImportSheet(.project(project.draft, save: model.hasEdits ? { try await save() } : nil)) { model.board.uploaded($0) }
            }
        case .history: BuildHistoryView(model: model, repair: desk.repair)
        case .version(let number): BuildDetailsSheet(model: model, number: number, repair: desk.repair)
        case .release(let release): ReleaseSheet(model: model, release: release)
        case .publish: PublishSheet(model: model, open: open)
        case .preview: if let project = model.project { StorePreview(project: project) }
        case .code: ProjectCodeSheet(model: model)
        case .conflict: ConflictSheet(model: model)
        case .agent: HandoffSheet(AgentBriefing(game: model.id, isRegistered: true), api: model.api)
        }
    }

    private var desk: ProjectDesk { ProjectDesk(model: model, isOnline: NetworkStatus.shared.isOnline, open: open) }

    private func save() async throws -> GameDraft {
        if let failure = await model.save() { throw failure }
        guard let project = model.project else { throw ProjectFailure.missing }
        return project.draft
    }
}

/// Somebody else saved another listing in the meantime.
struct ConflictSheet: View {
    let model: ProjectModel
    @State private var failure: ProjectFailure?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            SheetHeader(tr("studio.edit.conflict.title"), showsClose: false)
            Group {
                Text(tr("studio.edit.conflict.body")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                if let failure { Hint(tr(failure.key), icon: .alert, tone: .danger) }
                VStack(spacing: OnvoSpacing.sm) {
                    OnvoButton(tr("studio.edit.conflict.keep"), size: .large, fullWidth: true, isLoading: model.work != nil) {
                        Task { await keep() }
                    }
                    OnvoButton(tr("studio.edit.conflict.load"), kind: .secondary, size: .large, fullWidth: true) {
                        Task {
                            await model.discard()
                            dismiss()
                        }
                    }
                    .disabled(model.work != nil)
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, OnvoSpacing.lg)
        .fittedSheet()
        .interactiveDismissDisabled()
    }

    private func keep() async {
        model.keepMine()
        failure = await model.save()
        // The edits stay either way, and the page offers to save them.
        if failure == nil { dismiss() }
    }
}

extension View {
    /// A sheet as high as its content, which scrolls once it is higher than the screen.
    func fittedSheet() -> some View { modifier(FittedSheet()) }
}

private struct FittedSheet: ViewModifier {
    @State private var height: CGFloat = 320

    func body(content: Content) -> some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.height(max(height, 160))])
        .presentationDragIndicator(.hidden)
    }
}
