import SwiftUI

/// What a filter without games says, with games that could be next there.
struct ProjectsEmpty: View {
    let board: ProjectBoard
    @Binding var filter: AppLink.ProjectFilter
    let create: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        if board.projects.isEmpty {
            EmptyState(art: .games, title: tr("studio.empty.all.title"), message: tr("studio.empty.all.body")) {
                OnvoButton(tr("studio.list.new"), icon: .plus, action: create)
            }
        } else if filter == .drafts {
            EmptyState(icon: .pencil, title: tr("studio.empty.drafts.title"), message: tr("studio.empty.all.body")) {
                OnvoButton(tr("studio.list.new"), icon: .plus, action: create)
            }
        } else {
            VStack(spacing: OnvoSpacing.xl) {
                EmptyState(icon: filter == .live ? .link : .store, title: title, message: message)
                if !suggested.isEmpty {
                    VStack(spacing: OnvoSpacing.md) { ForEach(suggested, content: suggestion) }
                        .readableWidth()
                }
                OnvoButton(tr("studio.empty.action.all"), kind: .plain) { filter = .all }
            }
        }
    }

    private var title: String { tr(filter == .live ? "studio.empty.link.title" : "studio.empty.store.title") }

    private var message: String {
        guard filter == .live else { return tr("studio.empty.store.body") }
        return tr(suggested.contains { $0.latest > 0 } ? "studio.empty.link.body" : "studio.empty.link.bodyNoBuild")
    }

    /// Games with a version come first: they are one step away.
    private var suggested: [Project] {
        let open = board.projects.filter { filter == .live ? $0.place == .drafts : $0.live == nil }
        return Array((open.filter { $0.latest > 0 } + open.filter { $0.latest == 0 }).prefix(3))
    }

    private func suggestion(_ project: Project) -> some View {
        Button { open(project) } label: {
            HStack(spacing: OnvoSpacing.md) {
                CoverImage(project.images.first, title: StudioText.title(project), radius: OnvoRadius.md).frame(width: 84)
                VStack(alignment: .leading, spacing: 2) {
                    Text(StudioText.title(project)).onvoFont(.label).foregroundStyle(OnvoColor.text).lineLimit(2)
                    Text(action(project)).onvoFont(.meta).foregroundStyle(OnvoColor.accent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(OnvoSpacing.md)
            .cardSurface(radius: OnvoRadius.xxl)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressableButtonStyle(scale: 0.98))
    }

    private func action(_ project: Project) -> String {
        guard project.latest > 0 else { return tr("studio.empty.action.draft") }
        return tr(filter == .live ? "studio.empty.action.link" : "studio.empty.action.store")
    }

    private func open(_ project: Project) {
        let section: AppLink.ProjectSection? = project.latest == 0 ? nil : filter == .live ? .link : .review
        router.show(.project(ProjectTarget(id: project.id, section: section)))
    }
}
