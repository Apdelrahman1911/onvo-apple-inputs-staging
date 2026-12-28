import SwiftUI

/// One version: play it, hand it out, bring it into the Store, or build on it.
struct BuildDetailsSheet: View {
    let model: ProjectModel
    let number: Int
    /// Opens the place where an issue of the review is repaired.
    let repair: (GameReview.Issue) -> Void
    /// Closes the sheet below, too, when something else opens.
    var leave: () -> Void = {}
    @State private var build: GameBuild?
    @State private var problem: ProjectFailure?
    @State private var failure: ProjectFailure?
    @State private var release: ReleaseStep?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private struct ReleaseStep: Identifiable {
        let release: Release
        var id: Release { release }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("studio.build.details"))
            ScrollView {
                Group {
                    if let build = shown, let project = model.project {
                        content(build, project)
                    } else if let problem {
                        EmptyState(icon: .alert, title: tr(problem.key)) {
                            OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary, task: load)
                        }
                    } else {
                        VStack(spacing: OnvoSpacing.lg) {
                            SkeletonBox(radius: OnvoRadius.xxl).aspectRatio(16 / 9, contentMode: .fit)
                            SkeletonLine(width: 180, height: 20)
                        }
                        .skeleton()
                    }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
                .readableWidth()
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .task { await load() }
        .sheet(item: $release) { ReleaseSheet(model: model, release: $0.release) }
    }

    /// The list has the newer review.
    private var shown: GameBuild? { model.builds.items.first { $0.version == number } ?? build }
    private var canWrite: Bool { NetworkStatus.shared.isOnline && model.work == nil }

    private func load() async {
        problem = nil
        do { build = try await model.build(number) } catch { problem = ProjectFailure(error) }
    }

    // MARK: Content

    private func content(_ build: GameBuild, _ project: Project) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                // The second picture shows the game itself. The cover is on the page already.
                CoverImage(build.manifest.images.dropFirst().first ?? build.manifest.cover, title: StudioText.title(build), radius: OnvoRadius.xxl)
                    .accessibilityHidden(true)
                HStack(spacing: OnvoSpacing.sm) {
                    Text(tr("studio.build.version", ["version": number])).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                    BuildStateMark(state: project.state(of: build))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(StudioText.title(build)).onvoFont(.title).foregroundStyle(OnvoColor.text)
                    Text(StudioText.players(build.manifest) + " · " + StudioText.access(guests: build.manifest.guests))
                        .onvoFont(.callout)
                        .foregroundStyle(OnvoColor.textSecondary)
                }
                OnvoButton(tr("studio.preview.play"), icon: .play, size: .large, fullWidth: true) {
                    dismiss()
                    leave()
                    ProjectPlayer(app: app).play(build, of: project)
                }
                if project.playID(for: number) == nil { Hint(tr("studio.preview.note"), icon: .lock) }
            }
            if let failure { Hint(tr(failure.key), icon: .alert, tone: .danger) }
            GroupedSection(isRaised: true) {
                link(project)
                store(build, project)
                ActionRow(tr("studio.build.reuse"), detail: model.hasEdits ? tr("studio.build.saveFirst") : nil, icon: .layers) {
                    release = ReleaseStep(release: .reuse(number))
                }
                .disabled(!canWrite || model.hasEdits)
            }
            if let review = build.review, review.decision == .changesRequested {
                ReviewIssues(review: review, repair: repair)
            }
            facts(build)
        }
    }

    @ViewBuilder
    private func link(_ project: Project) -> some View {
        if let link = project.link, link.version == number {
            ActionRow(tr("studio.link.copy"), detail: tr("studio.link.isLive", ["version": number]), icon: .link) {
                UIPasteboard.general.string = GamePlayAddress.url(link.id).absoluteString
                app.toasts.success(tr("studio.link.copied"))
            }
        } else {
            ActionRow(tr(project.link == nil ? "studio.link.goLive" : "studio.link.setLive"), icon: .link) {
                release = ReleaseStep(release: .linkVersion(number))
            }
            .disabled(!canWrite)
        }
    }

    @ViewBuilder
    private func store(_ build: GameBuild, _ project: Project) -> some View {
        if project.live == number {
            ActionRow(tr("studio.store.view"), icon: .store, accessory: .chevron) {
                dismiss()
                leave()
                app.router.open(.game(GameTarget(id: project.id)))
            }
        } else if build.review?.decision == .pending {
            OnvoRow(tr("studio.store.step.review"), value: tr("ui.status.inReview"))
        } else if build.review?.decision == .changesRequested {
            OnvoRow(tr("studio.store.step.review"), value: tr("studio.store.changes"))
        } else if build.review?.decision == .approved {
            ActionRow(tr("studio.build.publish"), icon: .store) { release = ReleaseStep(release: .publish(number)) }.disabled(!canWrite)
        } else {
            ActionRow(tr("studio.build.review"), icon: .store, isLoading: model.work == .review) {
                Task {
                    failure = nil
                    failure = await model.review(number)
                    if failure == nil { await load() }
                }
            }
            .disabled(!canWrite && model.work != .review)
        }
    }

    private func facts(_ build: GameBuild) -> some View {
        GroupedSection(isRaised: true) {
            if let date = StudioText.time(build.createdAt) { OnvoRow(tr("studio.build.deployed"), value: date) }
            if let date = StudioText.time(build.review?.reviewedAt) { OnvoRow(tr("studio.build.reviewed"), value: date) }
            ActionRow(tr("studio.build.checksum"), value: OnvoFormat.leftToRight(String(build.sha256.prefix(12)))) {
                UIPasteboard.general.string = build.sha256
                app.toasts.success(tr("studio.build.checksum.copied"))
            }
        }
    }
}

#if DEBUG
#Preview("Version") {
    Color.clear.sheet(isPresented: .constant(true)) { BuildDetailsSheet(model: ProjectSamples.model, number: 3) { _ in } }.previewsApp()
}
#endif
