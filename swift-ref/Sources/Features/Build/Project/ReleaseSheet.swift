import SwiftUI

/// A step that players notice, or that makes a version.
enum Release: Hashable {
    /// Create or update the link with the listing as it is on the page.
    case link
    /// Put one version on the link, as it is.
    case linkVersion(Int)
    case removeLink
    case publish(Int)
    case unpublish
    case reuse(Int)

    var isDestructive: Bool { self == .removeLink || self == .unpublish }
}

/// Says what is about to happen, for whom, and with which version.
struct ReleaseSheet: View {
    let model: ProjectModel
    let release: Release
    @State private var failure: ProjectFailure?
    @State private var people = People.checking
    @State private var restarts = false
    @State private var isRunning = false
    @State private var build: GameBuild?
    @Environment(\.dismiss) private var dismiss

    private enum People: Equatable { case checking, known(GameImpact), unknown, stale }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            SheetHeader(title, onClose: { if !isRunning { dismiss() } })
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                subject
                Text(sentence).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                    ForEach(facts, id: \.text) { Hint($0.text, icon: $0.icon) }
                }
                if replaces { audience }
                if let failure { Hint(tr(failure.key), icon: .alert, tone: .danger) }
                if isRunning, let work = model.work { Hint(StudioText.work(work), icon: .clock) }
                buttons
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        .padding(.bottom, OnvoSpacing.lg)
        .fittedSheet()
        .interactiveDismissDisabled(isRunning)
        .onvoAnimation(value: people)
        .onvoAnimation(value: failure)
        .task {
            if let number { build = try? await model.build(number) }
            if replaces { await count() }
        }
        .onAppear { if release.isDestructive { Haptics.play(.warning) } }
    }

    private var project: Project? { model.project }

    /// The version this is about, when it is a certain one.
    private var number: Int? {
        switch release {
        case .linkVersion(let version), .publish(let version), .reuse(let version): version
        case .link: model.isCurrent ? project?.latest : nil
        case .removeLink: project?.link?.version
        case .unpublish: project?.live
        }
    }

    /// People may be playing another version of the Store right now.
    private var replaces: Bool {
        guard case .publish(let version) = release, let live = project?.live else { return false }
        return live != version
    }

    // MARK: Words

    private var title: String {
        switch release {
        case .link: tr(project?.link == nil ? "studio.link.create" : "studio.link.update")
        case .linkVersion: tr(project?.link == nil ? "studio.link.goLive" : "studio.link.setLive")
        case .removeLink: tr(project?.live == nil ? "studio.link.offline" : "studio.link.retire")
        case .publish: tr("studio.store.publishTitle")
        case .unpublish: tr("studio.store.remove")
        case .reuse: tr("studio.build.reuse.title")
        }
    }

    private var sentence: String {
        switch release {
        case .link, .linkVersion: tr(project?.link == nil ? "studio.confirm.link.create" : "studio.confirm.link.update")
        case .removeLink: tr("studio.confirm.link.remove")
        case .publish: tr("studio.confirm.store.publish")
        case .unpublish: tr("studio.confirm.store.remove")
        case .reuse(let version): tr("studio.build.reuse.body", ["version": version])
        }
    }

    private var action: String {
        switch release {
        case .link: tr(ReleaseSheet.linkKey(model))
        case .publish(let version): tr("studio.store.publish", ["version": version])
        case .reuse: tr("studio.build.reuse.action")
        default: title
        }
    }

    /// The same words on the page and here.
    static func linkKey(_ model: ProjectModel) -> String {
        if model.project?.link == nil { return model.hasEdits ? "studio.link.createSave" : "studio.link.create" }
        return model.hasEdits ? "studio.link.updateSave" : "studio.link.update"
    }

    private var versionLine: String {
        let before: Int? = switch release {
        case .link, .linkVersion: project?.link?.version
        case .publish: project?.live
        default: nil
        }
        guard let number else { return tr("studio.confirm.newVersion") }
        if let before, before != number { return tr("studio.confirm.versionChange", ["from": before, "to": number]) }
        return tr("studio.build.version", ["version": number])
    }

    private var facts: [(text: String, icon: OnvoIcon)] {
        var facts: [(String, OnvoIcon)] = []
        // Settings belong to a version, so the draft may say something else.
        let guests: Bool? = switch release {
        case .link: model.form?.allowsGuests
        case .linkVersion, .publish: build?.manifest.guests
        default: nil
        }
        if let guests { facts.append((tr(guests ? "studio.confirm.guests" : "studio.confirm.account"), guests ? .people : .lock)) }
        switch release {
        case .link, .linkVersion, .removeLink:
            facts.append((tr(project?.live == nil ? "studio.confirm.storeHidden" : "studio.confirm.storeStays"), .store))
        case .publish, .unpublish:
            if let link = project?.link { facts.append((tr("studio.confirm.linkStays", ["version": link.version]), .link)) }
        case .reuse: break
        }
        return facts
    }

    // MARK: Parts

    private var subject: some View {
        let name = build.map(StudioText.title) ?? model.form.map(StudioText.title) ?? ""
        return HStack(spacing: OnvoSpacing.md) {
            CoverImage(build?.manifest.cover ?? project?.listing.cover, title: name, radius: OnvoRadius.lg).frame(width: 104)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).onvoFont(.headline).foregroundStyle(OnvoColor.text).lineLimit(3)
                Text(versionLine).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var audience: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            switch people {
            case .checking: Hint(tr("studio.impact.checking"), icon: .people)
            case .unknown: Hint(tr("studio.impact.unavailable"), icon: .people)
            case .known(let impact): Hint(Self.text(impact), icon: .people)
            case .stale:
                Hint(tr("studio.impact.stale"), icon: .warning, tone: .warning)
                OnvoButton(tr("studio.project.refresh"), icon: .refresh, kind: .secondary, size: .small) {
                    Task {
                        people = .checking
                        await model.reload()
                        await count()
                    }
                }
            }
            ToggleRow(tr("studio.impact.restart"), detail: tr(restarts ? "studio.impact.restart.note" : "studio.impact.notify.note"),
                      isOn: $restarts)
                .padding(.vertical, 6)
                .cardSurface(isRaised: true)
                .disabled(isRunning)
        }
    }

    static func text(_ impact: GameImpact) -> String {
        guard let players = impact.players, let rooms = impact.rooms else { return tr("studio.impact.unavailable") }
        return players == 0 && rooms == 0 ? tr("studio.impact.none")
            : tr("studio.impact.now", ["players": OnvoFormat.grouped(players), "rooms": OnvoFormat.grouped(rooms)])
    }

    private var buttons: some View {
        VStack(spacing: OnvoSpacing.sm) {
            OnvoButton(action, kind: release.isDestructive ? .destructive : .primary, size: .large, fullWidth: true, isLoading: isRunning) {
                Task { await run() }
            }
            .disabled(!canRun)
            OnvoButton(tr("studio.confirm.cancel"), kind: .plain, fullWidth: true) { dismiss() }.disabled(isRunning)
        }
    }

    private var canRun: Bool {
        guard NetworkStatus.shared.isOnline, isRunning || model.work == nil else { return false }
        return !replaces || (people != .checking && people != .stale)
    }

    // MARK: Work

    private func count() async {
        do {
            let impact = try await model.api.build.impact(model.id)
            people = impact.live != project?.live ? .stale : impact.players == nil || impact.rooms == nil ? .unknown : .known(impact)
        } catch {
            if !Task.isCancelled { people = .unknown }
        }
    }

    private func run() async {
        guard !isRunning else { return }
        isRunning = true
        failure = nil
        // Leaving the app for a moment does not stop it.
        let time = PublishTime()
        failure = switch release {
        case .link: await model.goLive()
        case .linkVersion(let version): await model.setLink(version)
        case .removeLink: await model.removeLink()
        case .publish(let version): await model.publish(version, replacing: project?.live, restartsPlayers: replaces && restarts)
        case .unpublish: await model.removeFromStore()
        case .reuse(let version): await model.reuse(version)
        }
        time.end()
        isRunning = false
        if let failure {
            Haptics.play(.failure)
            if failure == .liveChanged { people = .stale }
        } else if model.conflict == nil {
            Haptics.play(.success)
            dismiss()
        }
    }
}

#if DEBUG
#Preview("Create link") {
    Color.clear.sheet(isPresented: .constant(true)) { ReleaseSheet(model: ProjectSamples.model, release: .link) }.previewsApp()
}
#Preview("Remove, Arabic") {
    Color.clear.sheet(isPresented: .constant(true)) { ReleaseSheet(model: ProjectSamples.model, release: .unpublish) }
        .previewsApp().environment(\.layoutDirection, .rightToLeft).environment(\.dynamicTypeSize, .accessibility3)
}
#endif
