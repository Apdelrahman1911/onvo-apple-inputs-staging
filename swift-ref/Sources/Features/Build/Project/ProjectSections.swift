import SwiftUI

/// The four editors, each with what is set there now.
struct PageSection: View {
    let desk: ProjectDesk
    let form: ListingForm
    let pictures: Int

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            GroupedSection {
                ActionRow(tr("studio.section.listing"), detail: tr("studio.section.listing.note"), icon: .text, accessory: .chevron) {
                    desk.open(.details(nil))
                }
                ActionRow(tr("studio.section.artwork"), detail: tr("studio.section.artwork.note"), icon: .image,
                          value: OnvoFormat.leftToRight("\(pictures) / \(desk.model.project?.galleryLimit ?? GameLimits.images)"), accessory: .chevron) { desk.open(.artwork) }
                ActionRow(tr("studio.section.players"), detail: players, icon: .people, accessory: .chevron) { desk.open(.players) }
                ActionRow(tr("studio.section.display"), detail: tr("studio.display.layout.\(form.layout.rawValue)"), icon: .phoneDevice,
                          accessory: .chevron) { desk.open(.display) }
            }
            .disabled(desk.model.work != nil)
        }
    }

    private var players: String {
        guard form.isOnline else { return tr("studio.players.mode.solo") }
        return tr("studio.players.max", count: form.capacity) + " · " + StudioText.access(guests: form.allowsGuests)
    }
}

/// The newest versions and the way to all of them.
struct BuildsSection: View {
    let desk: ProjectDesk
    let project: Project

    var body: some View {
        let list = desk.model.builds
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("studio.section.builds")) {
                IconButton(.refresh, label: tr("studio.project.refresh"), size: 34) { Task { await desk.model.refreshVersions() } }
                    .disabled(!desk.canWrite)
            }
            GroupedSection {
                if project.latest == 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("studio.build.empty.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                        Text(tr("studio.build.empty.body")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                    }
                    .padding(.horizontal, OnvoSpacing.lg)
                    .padding(.vertical, 10)
                } else if case .failed = list.phase, list.items.isEmpty {
                    InfoNote(tr("studio.build.failed"), icon: .alert, actionTitle: tr("timeline.retry")) { Task { await list.refresh() } }
                        .padding(.horizontal, OnvoSpacing.md)
                } else if list.items.isEmpty {
                    SkeletonList(2) { SkeletonRow() }.padding(.horizontal, OnvoSpacing.lg)
                } else {
                    ForEach(list.items.prefix(3)) { build in
                        Button { desk.open(.version(build.version)) } label: { BuildRow(build: build, project: project) }.buttonStyle(.row)
                    }
                    if project.latest > 3 {
                        ActionRow(tr("studio.build.history"), icon: .clock, accessory: .chevron) { desk.open(.history) }
                    }
                }
                ActionRow(tr("studio.build.new"), detail: desk.model.hasEdits ? tr("studio.build.saveFirst") : nil, icon: .upload) {
                    desk.open(.files)
                }
                .disabled(!desk.canWrite || desk.model.hasEdits)
            }
        }
    }
}

/// Whether an AI agent can send versions of this game.
struct AgentSection: View {
    let desk: ProjectDesk
    let project: Project
    @Environment(AppModel.self) private var app

    var body: some View {
        let model = desk.model
        GroupedSection {
            ActionRow(title, detail: note, icon: .bot, accessory: .chevron) {
                Task {
                    // The agent works on what the server has.
                    if model.hasEdits, let failure = await model.save() {
                        // A conflict opens its own sheet.
                        if failure != .conflict { app.toasts.error(tr(failure.key)) }
                        return
                    }
                    desk.open(.agent)
                }
            }
            .disabled(!desk.canWrite)
        }
    }

    private var title: String {
        if let agent = desk.model.deployingAgent {
            return agent.label.isEmpty || agent.label == "Agent key" ? tr("studio.agent.connected") : agent.label
        }
        return tr(project.latest == 0 ? "studio.agent.setup" : "studio.agent.deploy")
    }

    private var note: String {
        if desk.model.deployingAgent != nil {
            return tr(desk.model.isAgentLimited ? "studio.agent.limited.note" : "studio.agent.connected.note")
        }
        return tr(project.latest == 0 ? "studio.agent.setup.note" : "studio.agent.deploy.note")
    }
}
