import SwiftUI

/// How all own games are doing together. A chip shows one of them alone.
struct StudioAnalyticsView: View {
    @State private var game: String?
    @Environment(AppModel.self) private var app

    private var board: ProjectBoard { .of(app) }
    /// Nobody has played a game that was never shared.
    private var games: [Project] { board.projects.filter { $0.live != nil || $0.link != nil } }

    var body: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.lg) {
                if games.count > 1 {
                    ChipBar(selection: $game, choices: [Choice(nil, tr("studio.list.filter.all"))] + games.map { Choice($0.id, $0.title) },
                            label: tr("studio.list.filter"))
                }
                ProjectAnalytics(project: games.first { $0.id == game })
                    .id(game)
                    .padding(.horizontal, OnvoSpacing.page)
                    .readableWidth()
            }
            .padding(.top, OnvoSpacing.sm)
            .padding(.bottom, OnvoSpacing.section)
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(tr("studio.tab.analytics"))
        .navigationBarTitleDisplayMode(.inline)
        .task { if board.projects.isEmpty { await board.refresh() } }
    }
}
