import SwiftUI

/// One of the own games, as the same poster that everybody sees, with where it stands on top.
struct ProjectPoster: View {
    let project: Project
    let hasEdits: Bool

    var body: some View {
        GameArtCard(project.images.first, title: StudioText.title(project)) {
            Text(ProjectFacts.text(project, isShort: true))
        } top: {
            ProjectStatusMark(status: project.status, isOnArt: true)
            Spacer(minLength: 0)
            if hasEdits {
                Icon(.pencil, size: 15).foregroundStyle(.white).frame(width: 26, height: 26).background(.black.opacity(0.62), in: Circle())
            }
        }
        .coverSource(project.coverID, radius: OnvoRadius.xxl)
        .modifier(ProjectSpeech(project: project, hasEdits: hasEdits))
    }
}

extension Project {
    /// The cover grows into the page of the project.
    var coverID: String { "project/" + id }
}

/// "Up to 8 players · v3 · 24 Dec 2026"
@MainActor
private enum ProjectFacts {
    static func text(_ project: Project, isShort: Bool) -> String {
        let version = project.latest > 0 ? StudioText.version(project.latest) : tr("studio.card.noBuild")
        let facts = [isShort ? nil : StudioText.capacity(project.listing), version, StudioText.date(project.updated)]
        return facts.compactMap { $0 }.joined(separator: " · ")
    }
}

private struct ProjectSpeech: ViewModifier {
    let project: Project
    let hasEdits: Bool

    func body(content: Content) -> some View {
        let details = ProjectFacts.text(project, isShort: false) + (hasEdits ? ". " + tr("studio.card.unsaved") : "")
        content
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("studio.card.a11y", ["title": StudioText.title(project),
                                                        "status": StudioText.status(project.status), "details": details]))
    }
}
