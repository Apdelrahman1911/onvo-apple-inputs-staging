import SwiftUI

/// Review and release require separate creator actions, even if a version is approved immediately.
struct PublishSheet: View {
    let model: ProjectModel
    let open: (ProjectSheet) -> Void
    @State private var isRunning = false
    @State private var isDone = false
    @State private var restarts = false
    @State private var impact: GameImpact?
    @State private var failure: ProjectFailure?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private var stage: Project.StoreStage { model.project?.storeStage(isCurrent: model.isCurrent) ?? .needsBuild }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(isDone ? "" : tr(stage.action), onClose: { if !isRunning { dismiss() } })
            if let project = model.project {
                VStack(spacing: OnvoSpacing.xl) {
                    if isDone { done(project) } else { form(project) }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.top, OnvoSpacing.xs)
                .padding(.bottom, OnvoSpacing.lg)
            }
        }
        .fittedSheet()
        .interactiveDismissDisabled(isRunning)
        .onvoAnimation(value: isDone)
        .onvoAnimation(value: model.work == nil)
        .task { impact = try? await model.api.build.impact(model.id) }
    }

    // MARK: Before

    @ViewBuilder
    private func form(_ project: Project) -> some View {
        let listing = project.listing, title = StudioText.title(project)
        GameArtCard(listing.cover, title: title, aspect: MeltingArt.wide * 1.24, isLarge: true) { Text(StudioText.players(listing)) } top: {
            FactPill(nil, tr("studio.section.store"), surface: .onArt)
            Spacer(minLength: 0)
        }
        GroupedSection(isRaised: true) {
            check(tr("studio.store.step.build"), StudioText.version(project.latest), isFine: project.latest > 0) { open(.files) }
            let hasText = !listing.description.allSatisfy(\.isWhitespace)
            check(tr("studio.section.listing"), hasText ? title : tr("studio.store.details.addDescription"), isFine: hasText) { open(.details(nil)) }
            check(tr("studio.section.artwork"), listing.images.isEmpty ? tr("studio.store.details.addCover") : "\(listing.images.count)", isFine: !listing.images.isEmpty) { open(.artwork) }
        }
        if let review = project.review, project.storeStage(isCurrent: model.isCurrent) == .changesRequested, !isRunning {
            VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
                Text(tr("studio.store.changes")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                ReviewIssues(review: review) { open(ProjectDesk.place(of: $0)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        if stage == .approved, let impact, project.live != nil, (impact.players ?? 0) > 0 {
            ToggleRow(tr("studio.impact.restart"), detail: ReleaseSheet.text(impact), isOn: $restarts).padding(.vertical, 6).cardSurface(isRaised: true).disabled(isRunning)
        }
        VStack(spacing: OnvoSpacing.md) {
            if let failure { Hint(tr(failure.key), icon: .alert, tone: .danger) }
            if stage == .inReview {
                OnvoButton(tr("studio.project.refresh"), icon: .refresh, kind: .secondary, task: { await model.reload() })
            } else if stage == .changesRequested {
                OnvoButton(tr(stage.action), size: .large, fullWidth: true) { open(.details(nil)) }
            } else if stage != .published {
                OnvoButton(tr(stage.action), size: .large, fullWidth: true, isLoading: isRunning) { Task { await run() } }
                    .disabled(!NetworkStatus.shared.isOnline || project.latest == 0 || (!isRunning && model.work != nil))
            }
            Text(isRunning ? model.work.map(StudioText.work) ?? tr("studio.project.working") : tr(stage.note(hasLive: project.live != nil)))
                .onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).multilineTextAlignment(.center).contentTransition(.opacity)
        }
    }

    private func check(_ title: String, _ detail: String, isFine: Bool, fix: @escaping () -> Void) -> some View {
        Button(action: fix) {
            HStack(spacing: OnvoSpacing.md) {
                Icon(isFine ? .checkCircle : .alert, filled: isFine, size: 22).foregroundStyle(isFine ? OnvoColor.ring : OnvoColor.warning)
                Text(title).onvoFont(.callout).foregroundStyle(OnvoColor.text)
                Spacer(minLength: OnvoSpacing.md)
                Text(verbatim: detail).onvoFont(.callout).foregroundStyle(isFine ? OnvoColor.textSecondary : OnvoColor.text).lineLimit(1)
                Icon(.chevronRight, size: 17).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(.horizontal, OnvoSpacing.lg)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .disabled(isRunning)
        .accessibilityElement(children: .combine)
    }

    // MARK: After

    private func done(_ project: Project) -> some View {
        VStack(spacing: OnvoSpacing.xl) {
            Icon(.check, size: 44).foregroundStyle(OnvoColor.onAction).frame(width: 96, height: 96).background(OnvoColor.action, in: Circle())
                .shadow(color: OnvoColor.action.opacity(0.5), radius: 28, y: 8)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
            VStack(spacing: 6) {
                Text(tr("studio.store.done", ["version": project.live ?? project.latest])).onvoFont(.title).foregroundStyle(OnvoColor.text)
                Text(verbatim: StudioText.title(project)).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            }
            .multilineTextAlignment(.center)
            VStack(spacing: OnvoSpacing.sm) {
                OnvoButton(tr("studio.next.share"), icon: .share, size: .large, fullWidth: true) {
                    let (app, id) = (app, project.id)
                    dismiss()
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        do { app.router.present(.shareGame(try await app.api.games.card(id), room: nil)) } catch { app.toasts.failure(error) }
                    }
                }
                OnvoButton(tr("studio.store.view"), kind: .secondary, size: .large, fullWidth: true) {
                    dismiss()
                    app.router.open(.game(GameTarget(id: project.id)))
                }
            }
        }
        .padding(.top, OnvoSpacing.sm)
    }

    // MARK: Work

    private func run() async {
        guard !isRunning, model.project != nil else { return }
        isRunning = true
        failure = nil
        // Leaving the app for a moment does not stop it.
        let time = PublishTime()
        defer {
            time.end()
            isRunning = false
        }
        guard let project = model.project, stage != .inReview, stage != .changesRequested, stage != .published else { return }
        guard stage == .approved else {
            if let problem = await model.review(isQuiet: true) { return stop(problem) }
            Haptics.play(stage == .changesRequested ? .warning : .success)
            return
        }
        if let problem = await model.publish(project.latest, replacing: project.live, restartsPlayers: restarts) { return stop(problem) }
        Haptics.play(.success)
        isDone = true
    }

    /// Nil when the check asks for something. The sheet says what.
    private func stop(_ problem: ProjectFailure?) {
        failure = problem == .conflict ? nil : problem
        Haptics.play(problem == nil ? .warning : .failure)
    }
}
