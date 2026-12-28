import SwiftUI

/// Which of the own games gets the files.
struct ProjectChoice: View {
    let onPick: (GameDraft) -> Void
    @State private var list: PagedList<GameDraft>
    @Environment(\.dismiss) private var dismiss

    init(api: OnvoAPI, onPick: @escaping (GameDraft) -> Void) {
        self.onPick = onPick
        _list = State(initialValue: PagedList(api.build.source()))
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("studio.list.title"))
            ScrollView {
                LazyVStack(spacing: 0) {
                    switch list.phase {
                    case .idle: skeleton
                    case .loading where list.items.isEmpty: skeleton
                    case .failed(let error): ErrorState(error) { Task { await list.refresh() } }.padding(.top, 60)
                    default:
                        if list.isEmpty {
                            EmptyState(icon: .hammer, title: tr("agents.access.chooseGame"), message: tr("studio.list.signedOut.body"))
                                .padding(.top, 60)
                        }
                        ForEach(list.items) { project in
                            Button {
                                onPick(project)
                                dismiss()
                            } label: {
                                ProjectLine(project: project).padding(.horizontal, OnvoSpacing.page).padding(.vertical, OnvoSpacing.sm)
                            }
                            .buttonStyle(.row)
                            .onAppear { list.loadMore(after: project) }
                        }
                        if let error = list.moreError {
                            InlineErrorState(error: error) { Task { await list.loadMore() } }
                        } else if list.isLoadingMore {
                            ProgressView().padding()
                        }
                    }
                }
                .readableWidth()
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .task { await list.load() }
    }

    private var skeleton: some View {
        ForEach(0..<6, id: \.self) { _ in
            HStack(spacing: OnvoSpacing.md) {
                SkeletonBox(radius: OnvoRadius.md).frame(width: 72, height: 45)
                SkeletonLine(width: 150)
                Spacer()
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.sm)
        }
    }
}

/// A project in one line: its cover, name and newest version.
struct ProjectLine: View {
    let project: GameDraft
    var isChosen = false

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            CoverImage(project.images.first, title: title, radius: OnvoRadius.md)
                .frame(width: 72)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).onvoFont(.label).foregroundStyle(OnvoColor.text).lineLimit(2).autoDirection(title)
                Text(verbatim: project.latest > 0 ? "v\(project.latest)" : OnvoFormat.leftToRight(project.id))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isChosen { Icon(.check, size: 20).foregroundStyle(OnvoColor.accent).accessibilityHidden(true) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var title: String { StudioText.title(Project(project)) }
}
