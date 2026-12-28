import Foundation

/// Starts versions of an own game. A private one runs without rooms, rating or play count.
@MainActor
struct ProjectPlayer {
    let app: AppModel

    func play(_ build: GameBuild, of project: Project?) {
        // What everybody can play opens on its public page.
        if let address = project?.playID(for: build.version) { return app.router.open(.game(GameTarget(id: address))) }
        let user = app.status?.user
        app.play.preview(Game(preview: build, creator: user?.username ?? "",
                              creatorProfile: GameCreator(id: user?.id ?? "", displayName: user?.displayName, avatarUrl: user?.avatarUrl)))
    }

    /// From the list, which does not know the versions.
    func playNewest(of project: Project) async {
        if let address = project.playID(for: project.latest) { return app.router.open(.game(GameTarget(id: address))) }
        do {
            play(try await ProjectModel(project.id, board: .of(app)).build(project.latest), of: project)
        } catch {
            guard let failure = ProjectFailure(error) else { return }
            app.toasts.error(tr(failure == .offline ? failure.key : "studio.preview.failed"))
        }
    }
}
