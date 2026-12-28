import SwiftUI

/// The next step, the places where people can play the game, and everything on its page.
struct ProjectOverview: View {
    let desk: ProjectDesk
    let project: Project
    @Environment(AppModel.self) private var app

    private var model: ProjectModel { desk.model }
    private var stage: Project.StoreStage { project.storeStage(isCurrent: model.isCurrent) }

    var body: some View {
        VStack(spacing: OnvoSpacing.section) {
            if stage != .needsBuild, stage != .published { next }
            VStack(spacing: OnvoSpacing.md) {
                places
                PageSection(desk: desk, form: model.form ?? ListingForm(project.listing), pictures: model.edits?.artwork.count ?? project.images.count)
                AgentSection(desk: desk, project: project)
            }
        }
    }

    // MARK: Publishing

    /// Pending submissions leave the previous listing and link available.
    private var next: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            HStack(alignment: .top, spacing: OnvoSpacing.md) {
                Icon(stage == .changesRequested ? .alert : .store, size: 24)
                    .foregroundStyle(stage == .changesRequested ? OnvoColor.danger : OnvoColor.text)
                    .frame(width: 48, height: 48)
                    .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.lg))
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr(title)).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                    Text(tr(stage.note(hasLive: project.live != nil))).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if stage == .changesRequested, let review = project.review { ReviewIssues(review: review, repair: desk.repair) }
            if stage == .inReview {
                OnvoButton(tr("studio.project.refresh"), icon: .refresh, kind: .secondary, task: { await model.reload() })
            } else {
                OnvoButton(tr(stage.action), kind: .inverse, size: .large, fullWidth: true) {
                    desk.open(stage == .changesRequested ? .details(nil) : .publish)
                }
                    .disabled(!desk.canWrite)
            }
        }
        .padding(OnvoSpacing.lg)
        .cardSurface()
    }

    private var title: String {
        switch stage {
        case .inReview: "ui.status.inReview"
        case .changesRequested: "studio.store.changes"
        case .needsUpdate: "studio.next.updateStore"
        case .approved, .needsReview, .needsBuild, .published: "studio.store.publishTitle"
        }
    }

    // MARK: Places

    private var places: some View {
        GroupedSection {
            if let live = project.live {
                let detail = tr("studio.link.isLive", ["version": live]) + (project.liveInReview ? " · " + tr("ui.status.inReview") : "")
                ActionRow(tr("studio.section.store"), detail: detail, icon: .store, accessory: .chevron) {
                    app.router.open(.game(GameTarget(id: project.id)))
                }
            }
            if project.latest > 0 {
                ActionRow(tr("studio.store.preview"), icon: .eye, accessory: .chevron) { desk.open(.preview) }
                ToggleRow(tr("studio.section.link"), detail: linkNote, icon: .link, isOn: isLinked).disabled(!desk.canWrite)
            }
            if let link = project.link {
                if !model.isCurrent || link.version != project.latest {
                    ActionRow(tr("studio.link.update"), detail: tr("studio.link.changed"), icon: .refresh) {
                        Task { if let failure = await model.goLive(), failure != .conflict { app.toasts.error(tr(failure.key)) } }
                    }
                    .disabled(!desk.canWrite)
                }
                ActionRow(tr("studio.link.qr"), icon: .qrCode, accessory: .chevron) { desk.open(.code) }
            }
        }
    }

    private var linkNote: String {
        if let link = project.link { return tr(link.guests ? "studio.link.guests.note" : "studio.link.account.note") }
        return tr("studio.section.link.note")
    }

    /// Turning it off ends the address for everybody, so that is asked first.
    private var isLinked: Binding<Bool> {
        Binding(get: { project.link != nil }, set: { isOn in
            guard isOn else { return desk.open(.release(.removeLink)) }
            Task { if let failure = await model.goLive(), failure != .conflict { app.toasts.error(tr(failure.key)) } }
        })
    }
}
