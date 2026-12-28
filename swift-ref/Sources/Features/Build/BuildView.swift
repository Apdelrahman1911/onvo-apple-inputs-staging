import SwiftUI

/// The Build tab: a new idea first, then the chats and games somebody works on. The full lists
/// are pages of their own.
struct BuildView: View {
    @Environment(AppModel.self) private var app

    var body: some View { BuildHome(api: app.api) }
}

private struct BuildHome: View {
    @State private var plan: PlanModel
    @State private var topSignal = 0
    @State private var incoming: IncomingFile?
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    init(api: OnvoAPI) { _plan = State(initialValue: PlanModel(api: api)) }

    private struct IncomingFile: Identifiable {
        let id = UUID()
        let url: URL
    }

    private struct Owner: Equatable {
        let isMember: Bool
        let account: String?
    }

    private var stack: AppRouter.Stack { router.stacks[.build]! }
    private var isInFront: Bool { router.tab == .build && stack.path.isEmpty }

    var body: some View {
        CreateView(model: plan, isVisible: isInFront, topSignal: topSignal)
        .safeAreaInset(edge: .top, spacing: 0) { waitingFile }
        .navigationTitle(tr("shell.tab.build"))
        .toolbar {
            if app.isMember {
                ToolbarItem(placement: .topBarLeading) {
                    Button { router.open(.analytics) } label: { Label(tr("studio.tab.analytics"), onvo: .chart) }.tint(OnvoColor.text)
                }
            }
            if BuildDesk.of(app).isOn {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { router.open(.buildChats) } label: { Label(tr("build.chats.title"), onvo: .clock) }.tint(OnvoColor.text)
                }
            }
        }
        .task(id: Owner(isMember: app.isMember, account: app.status?.user.id)) {
            // A member without a known account started offline. Taking them for a guest would hide their plan.
            guard !app.isMember || app.status != nil else { return }
            await plan.use(app.status?.user.id)
        }
        .onChange(of: stack.retaps) { topSignal += 1 }
        .onChange(of: router.importFile, initial: true) {
            Task {
                // Sheets that were open when the file arrived are closed first.
                try? await Task.sleep(for: .milliseconds(350))
                takeFile()
            }
        }
        .onChange(of: app.isMember) {
            Task {
                // The sign-in sheet has to be gone before another one can open.
                try? await Task.sleep(for: .milliseconds(600))
                if app.isMember { takeFile() }
            }
        }
        .sheet(item: $incoming) { ImportSheet(.choose, file: $0.url) }
        .onDisappear {
            guard app.phase == .signedOut else { return }
            plan.forget()
            Task { await ProjectBoard.signedOut() }
        }
    }

    /// A guest signs in first. The file waits in the router until then.
    private func takeFile() {
        guard let file = router.importFile else { return }
        guard app.isMember else {
            return router.asMember(.build) {}
        }
        router.importFile = nil
        incoming = IncomingFile(url: file)
    }

    /// Still there after the sign-in sheet was closed.
    @ViewBuilder
    private var waitingFile: some View {
        if let file = router.importFile, !app.isMember {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: file.lastPathComponent).onvoFont(.label).foregroundStyle(OnvoColor.text)
                    .lineLimit(1).truncationMode(.middle).padding(.horizontal, OnvoSpacing.xs)
                InfoNote(tr("studio.create.file.guest"), icon: .document, tone: .highlight, actionTitle: tr("studio.list.signedOut.action")) {
                    router.asMember(.build) {}
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.sm)
            .readableWidth()
            .background(OnvoColor.canvas)
        }
    }
}

#if DEBUG
#Preview {
    let app = AppModel()
    return NavigationStack { BuildView() }.environment(app).environment(app.router).session(app.session)
}
#endif
