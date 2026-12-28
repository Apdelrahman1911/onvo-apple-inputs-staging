import SwiftUI

/// Every version of a game, newest first.
struct BuildHistoryView: View {
    let model: ProjectModel
    let repair: (GameReview.Issue) -> Void
    @State private var chosen: Chosen?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private struct Chosen: Identifiable { let id: Int }

    var body: some View {
        let list = model.builds
        VStack(spacing: 0) {
            SheetHeader(tr("studio.build.history"))
            List {
                if let project = model.project {
                    ForEach(list.items) { build in
                        Button { chosen = Chosen(id: build.version) } label: { BuildRow(build: build, project: project) }
                            .buttonStyle(.row)
                            .onAppear { list.loadMore(after: build) }
                            .swipeActions(edge: .trailing) { swipes(build, of: project) }
                            .plainRow()
                    }
                }
                ending(list).plainRow()
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshes { await model.refreshVersions() }
            .readableWidth()
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .sheet(item: $chosen) { BuildDetailsSheet(model: model, number: $0.id, repair: repair) { dismiss() } }
    }

    @ViewBuilder
    private func swipes(_ build: GameBuild, of project: Project) -> some View {
        Button {
            dismiss()
            ProjectPlayer(app: app).play(build, of: project)
        } label: { Label(tr("studio.project.preview"), onvo: .play) }
            .tint(OnvoColor.accent)
        if let link = project.link, link.version == build.version {
            Button {
                UIPasteboard.general.string = GamePlayAddress.url(link.id).absoluteString
                app.toasts.success(tr("studio.link.copied"))
            } label: { Label(tr("studio.link.copy"), onvo: .copy) }
        }
    }

    @ViewBuilder
    private func ending(_ list: PagedList<GameBuild>) -> some View {
        if let error = list.moreError {
            InlineErrorState(error: error) { Task { await list.loadMore() } }
        } else if list.isLoadingMore || (list.items.isEmpty && list.isRefreshing) {
            ProgressView().frame(maxWidth: .infinity).padding()
        } else if list.items.isEmpty {
            InfoNote(tr("studio.build.failed"), icon: .alert, actionTitle: tr("timeline.retry")) { Task { await list.refresh() } }
                .padding(OnvoSpacing.page)
        } else if list.hasMore {
            OnvoButton(tr("studio.build.older"), kind: .secondary, size: .small, task: { await list.loadMore() })
                .frame(maxWidth: .infinity)
                .padding()
        }
    }
}

private extension View {
    func plainRow() -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.clear)
    }
}
