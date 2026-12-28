import SwiftUI

/// What the permissions are for: the account, a project, a new game or a game in the Store.
struct AccessTarget: View {
    @Binding var limits: AgentLimits
    let catalog: AgentPermissions
    let games: AgentGames
    @State private var newID = ""
    @State private var link = ""
    @State private var linkProblem: String?
    @State private var isLooking = false
    @State private var typing = Debouncer(delay: .milliseconds(500))

    private var kind: AgentLimits.Target.Kind { limits.target.kind }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            GroupedSection(tr("agents.limits.access"), isRaised: true) {
                ActionRow(tr("agents.limits.account"), detail: tr("agents.limits.accountText"), icon: .person,
                          accessory: kind == .account ? .check : .none) { aim(at: .account) }
                ActionRow(tr("agents.access.game"), icon: .games, accessory: kind == .account ? .none : .check) {
                    if kind == .account { aim(at: games.ids.isEmpty ? .new : .mine) }
                }
            }
            if kind != .account { project }
        }
        .onAppear(perform: restore)
        .onDisappear { typing.cancel() }
    }

    private var project: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            GroupedSection(tr("agents.limits.project"), isRaised: true) {
                choice(.mine, "agents.limits.myGames")
                if kind == .mine {
                    ProjectRow(title: tr("agents.access.gameField"),
                               game: Binding { limits.target.game } set: { limits.aim(at: .mine($0), catalog) }, games: games)
                }
                choice(.new, "agents.limits.newGame")
                choice(.published, "agents.limits.published")
            }
            if kind == .new {
                OnvoTextField(tr("agents.limits.id"), text: $newID, error: idProblem, isLatin: true)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: newID) { if limits.target.game != newID { limits.aim(at: .new(newID), catalog) } }
            }
            if kind == .published { published }
        }
        .onvoAnimation(value: kind)
    }

    @ViewBuilder
    private var published: some View {
        OnvoTextField(tr("agents.limits.link"), text: $link, prompt: "onvo.me/games/…", error: linkProblem, isLatin: true)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .onChange(of: link) { look() }
        if isLooking {
            ProgressView().frame(maxWidth: .infinity)
        } else if let id = limits.target.game {
            HStack(spacing: OnvoSpacing.md) {
                CoverImage(games.cover(id), title: games.title(id), ratio: .square, radius: OnvoRadius.md).frame(width: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: games.title(id)).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(tr("agents.limits.remix")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func choice(_ kind: AgentLimits.Target.Kind, _ key: String) -> some View {
        ActionRow(tr(key), accessory: self.kind == kind ? .check : .none) { if self.kind != kind { aim(at: kind) } }
    }

    private var idProblem: String? {
        switch limits.problem(catalog, mine: games.ids) {
        case .id: tr("agents.limits.idError")
        case .idExists: tr("agents.limits.idExists")
        default: nil
        }
    }

    // MARK: Changing

    private func restore() {
        if case .new(let id) = limits.target { newID = id }
        if case .published(let id?, _) = limits.target { link = id }
    }

    private func aim(at kind: AgentLimits.Target.Kind) {
        Haptics.play(.select)
        switch kind {
        case .account:
            limits.aim(at: .account, catalog)
        case .mine:
            let projects = games.projects.value ?? []
            limits.aim(at: .mine(projects.count == 1 ? projects[0].id : nil), catalog)
        case .new:
            if newID.isEmpty { newID = AgentLimits.newID() }
            limits.aim(at: .new(newID), catalog)
        case .published:
            limits.aim(at: .published(nil, isOnline: false), catalog)
            if !link.isEmpty { look() }
        }
    }

    private func look() {
        typing.cancel()
        linkProblem = nil
        isLooking = false
        if case .published(let id?, _) = limits.target, AgentLimits.game(in: link) == id { return }
        limits.aim(at: .published(nil, isOnline: false), catalog)
        guard !link.isEmpty else { return }
        let asked = link
        typing {
            guard let id = AgentLimits.game(in: asked) else { return linkProblem = tr("agents.limits.linkError") }
            isLooking = true
            defer { if asked == link { isLooking = false } }
            do {
                let game = try await games.published(id)
                guard asked == link, kind == .published else { return }
                if let game {
                    limits.aim(at: .published(id, isOnline: game.manifest.online), catalog)
                } else {
                    linkProblem = tr("agents.limits.unavailable")
                }
            } catch {
                guard asked == link else { return }
                linkProblem = AgentText.problem(error).map { tr($0.textKey) }
            }
        }
    }
}
