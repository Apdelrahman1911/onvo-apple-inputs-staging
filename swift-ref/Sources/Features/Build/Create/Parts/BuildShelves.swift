import SwiftUI

/// The chats of the last days on the Build page, with the way to all of them.
struct RecentChats: View {
    let desk: BuildDesk
    let board: ProjectBoard
    @Environment(AppRouter.self) private var router

    var body: some View {
        if desk.isOn, !desk.sessions.isEmpty {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SectionHeader(tr("build.chats.recent"), actionTitle: tr("build.seeAll")) { router.open(.buildChats) }
                VStack(spacing: 0) {
                    ForEach(desk.sessions.prefix(3)) { session in
                        Button { router.open(.buildChat(id: session.id)) } label: {
                            BuildSessionRow(session: session, state: desk.state(of: session), project: session.game.flatMap(board.project))
                                .padding(.horizontal, OnvoSpacing.lg).padding(.vertical, 10)
                        }
                        .buttonStyle(.row)
                    }
                }
                .padding(.vertical, 6)
                .cardSurface()
                .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
            }
            .padding(.horizontal, OnvoSpacing.page)
            .readableWidth()
        }
    }
}

/// The own games on the Build page. The whole list is one tap away.
struct OwnGamesRail: View {
    let board: ProjectBoard
    @Environment(AppRouter.self) private var router
    @ScaledMetric(relativeTo: .subheadline) private var width: CGFloat = 200

    var body: some View {
        if !board.projects.isEmpty {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SectionHeader(tr("studio.list.title"), count: board.isComplete ? board.projects.count : nil,
                              actionTitle: tr("build.seeAll")) { router.open(.projects) }
                    .padding(.horizontal, OnvoSpacing.page)
                    .readableWidth()
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: OnvoSpacing.md) {
                        ForEach(board.projects.prefix(10)) { project in
                            Button { router.open(.project(ProjectTarget(id: project.id))) } label: { card(project) }
                                .buttonStyle(.pressable)
                        }
                    }
                }
                .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
            }
        }
    }

    private func card(_ project: Project) -> some View {
        let title = StudioText.title(project)
        return GameArtCard(project.images.first, title: title) { Text(StudioText.status(project.status)) } top: {}
            .coverSource(project.coverID, radius: OnvoRadius.xxl)
        .frame(width: min(width, 290))
        .accessibilityElement(children: .combine)
    }
}
