import SwiftUI

/// An app asks for access. It opens from a link, so nothing here is taken for granted: the name
/// is only what the app calls itself, and the answer goes back to known addresses alone.
struct AgentApprovalView: View {
    let requestID: String
    @State private var request: LoadState<AgentRequest> = .idle
    @State private var choice = AgentChoice()
    @State private var games: AgentGames?
    @State private var answering: Bool?
    @State private var problem: AgentProblem?
    @Environment(SettingsStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    init(requestID: String) { self.requestID = requestID }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("agents.access.title"))
            if let request = request.value {
                if request.local {
                    explanation("agents.approve.computer", .computer)
                } else if !AgentReturn.isKnown(host: request.destination) {
                    explanation("agents.approve.elsewhere", .globe)
                } else {
                    question(request)
                }
            } else if let error = request.error {
                failure(error)
            } else {
                ScrollView { SettingsSkeleton(groups: [1, 4], label: "agents.loading").padding(OnvoSpacing.page) }
            }
        }
        .environment(\.isOnSheet, true)
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .interactiveDismissDisabled(answering != nil)
        .task {
            if games == nil { games = AgentGames(api: app.api) }
            await load()
        }
    }

    private func load() async {
        guard request.value == nil else { return }
        request.begin()
        do { request.finish(.success(try await app.api.agents.request(requestID))) } catch { request.finish(.failure(error)) }
    }

    // MARK: Pages

    private func question(_ request: AgentRequest) -> some View {
        let handle = OnvoFormat.leftToRight("@" + (app.status?.user.username ?? ""))
        return ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                VStack(spacing: OnvoSpacing.md) {
                    AgentMark(mark: AgentSummary.Mark(label: request.name), size: 68)
                    Text(tr("agents.approve.question", ["name": request.name, "handle": handle]))
                        .onvoFont(.title2)
                        .foregroundStyle(OnvoColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(tr("agents.approve.returnTo", ["destination": OnvoFormat.leftToRight(request.destination)]))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                InfoNote(tr("agents.approve.app"), icon: .shield, tone: .warning)
                if let games { AccessPicker(choice: $choice, games: games) }
            }
            .padding(OnvoSpacing.page)
            .readableWidth()
            .disabled(answering != nil)
        }
        .bottomActionBar {
            VStack(spacing: OnvoSpacing.sm) {
                if let problem { Hint(tr(problem.textKey), icon: .alert, tone: .danger) }
                OnvoButton(tr("agents.approve.allow"), size: .large, fullWidth: true, isLoading: answering == true) { answer(true) }
                    .disabled(answering != nil || choice.consent(store.agents.catalog.value) == nil)
                OnvoButton(tr("confirm.cancel"), kind: .secondary, size: .large, fullWidth: true, isLoading: answering == false) { answer(false) }
                    .disabled(answering != nil)
            }
        }
    }

    private func explanation(_ key: String, _ icon: OnvoIcon) -> some View {
        ScrollView {
            EmptyState(icon: icon, title: tr("agents.approve.unavailable"), message: tr(key)) { back }
                .frame(maxWidth: .infinity)
                .padding(.vertical, OnvoSpacing.xxl)
        }
    }

    @ViewBuilder
    private func failure(_ error: any Error) -> some View {
        if (error as? APIError)?.httpStatus == 404 {
            explanation("agents.approve.expired", .clock)
        } else {
            ScrollView {
                EmptyState(art: .broken, title: tr("agents.approve.unavailable"),
                           message: tr(AgentProblem(error, isOnline: NetworkStatus.shared.isOnline).textKey)) {
                    VStack(spacing: OnvoSpacing.sm) {
                        OnvoButton(tr("dm.retry"), icon: .refresh, action: { Task { await load() } })
                        back
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, OnvoSpacing.xxl)
            }
        }
    }

    private var back: some View {
        OnvoButton(tr("agents.approve.back"), kind: .secondary) {
            router.afterClosing(dismiss) { $0.open(Route.settings(.agents)) }
        }
    }

    // MARK: The answer

    private func answer(_ isAllowed: Bool) {
        guard answering == nil else { return }
        guard NetworkStatus.shared.isOnline else { return problem = .offline }
        let consent = isAllowed ? choice.consent(store.agents.catalog.value) : nil
        guard !isAllowed || consent != nil else { return }
        answering = isAllowed
        problem = nil
        Task {
            defer { answering = nil }
            if isAllowed, choice.kind == .full, await !OwnerCheck.confirm() { return }
            do {
                let back = try await app.api.agents.answer(requestID, consent)
                if isAllowed {
                    Haptics.play(.success)
                    store.agents.expectApp()
                }
                dismiss()
                if AgentReturn.canOpen(back) { openURL(back) }
                await store.agents.load()
            } catch {
                if let error = error as? APIError, error.httpStatus == 404 {
                    // Too late: the question goes away as well.
                    request = .failed(error)
                } else {
                    problem = AgentText.problem(error)
                }
            }
        }
    }
}
