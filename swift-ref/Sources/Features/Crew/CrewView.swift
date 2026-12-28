import SwiftUI

/// The own crew: how it looks, who is in it, and the way to start one. Everybody sees what it is, also without the plan.
struct CrewView: View {
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership
    @State private var crew: LoadState<Crew> = .idle
    @State private var isBusy = false
    @State private var isInviting = false
    @State private var showsPlans = false
    @State private var gifted: Author?
    @State private var isEnding = false
    @State private var isLeaving = false

    var body: some View {
        SettingsPage(tr("crew.title")) {
            switch crew {
            case .idle, .loading: SettingsSkeleton()
            case .failed(let error): ErrorState(error) { Task { await load() } }
            case .loaded(let crew): page(crew)
            }
        }
        .refreshes { await load() }
        .task { await load() }
        .sheet(isPresented: $isInviting, onDismiss: { Task { await load() } }) {
            CrewInviteSheet(members: Set((crew.value?.members ?? []).map(\.id)), invited: Set((crew.value?.invites ?? []).map(\.id)),
                            needsPlan: crew.value?.verified != true)
        }
        .sheet(item: $gifted, onDismiss: { Task { await load() } }) { GiftSheet(person: $0) }
        .plansSheet(isPresented: $showsPlans, focus: MembershipFocus(plan: .creator, topic: .crew))
        .alert(tr("crew.end.title"), isPresented: $isEnding) {
            Button(tr("crew.end"), role: .destructive) { Task { await perform { try await app.api.crew.end() } } }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: {
            Text(tr("crew.end.text"))
        }
        .alert(tr("crew.leave.title", ["name": crew.value?.home?.name ?? ""]), isPresented: $isLeaving) {
            Button(tr("crew.leave"), role: .destructive) { Task { await perform { try await app.api.crew.leave() } } }
            Button(tr("confirm.cancel"), role: .cancel) {}
        }
    }

    @ViewBuilder
    private func page(_ crew: Crew) -> some View {
        if !crew.invitations.isEmpty { invitations(crew) }
        CrewStage(crew: crew)
        if crew.leads {
            if !crew.verified { look(crew) }
            people(crew)
        } else {
            VStack(spacing: OnvoSpacing.md) {
                OnvoButton(tr(crew.mayLead ? "crew.start" : "membership.action.chooseCreator"), size: .large, fullWidth: true, isLoading: isBusy) {
                    if crew.mayLead { change { try await app.api.crew.set() } } else { showsPlans = true }
                }
                Text(tr("crew.start.note"))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        if let home = crew.home { membershipSection(home) }
        if crew.leads, !crew.verified {
            GroupedSection {
                ActionRow(tr("crew.end"), icon: .trash, isDestructive: true) { isEnding = true }
            }
        }
    }

    // MARK: Look

    private func look(_ crew: Crew) -> some View {
        GroupedSection(tr("crew.look")) {
            ToggleRow(tr("crew.crown"), icon: .crown, isOn: Binding { crew.crown } set: { on in change { try await app.api.crew.set(crown: on) } })
            ToggleRow(tr("crew.square"), icon: .image, isOn: Binding { crew.square } set: { on in change { try await app.api.crew.set(square: on) } })
        }
        .disabled(isBusy)
    }

    // MARK: People

    private func people(_ crew: Crew) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(tr("crew.people"))
                Spacer()
                if !crew.verified {
                    Text(verbatim: PlayerText.fraction(crew.members.count + crew.invites.count, crew.limit))
                        .onvoFont(.meta).monospacedDigit().foregroundStyle(OnvoColor.textSecondary)
                }
            }
            OnvoButton(tr("crew.invite"), icon: .personPlus, size: .large, fullWidth: true) { isInviting = true }
                .disabled(!crew.verified && crew.members.count + crew.invites.count >= crew.limit)
            CrewRoster(crew: crew, logo: app.status?.user.avatarUrl, canGift: canGift,
                       onInvite: { isInviting = true }, onGift: { gifted = $0 }, onRemove: remove)
            if crew.members.isEmpty, crew.invites.isEmpty { Hint(tr("crew.people.empty")) }
        }
    }

    // MARK: Being in one

    private func membershipSection(_ home: Author) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            SectionHeader(tr("crew.mine"))
            PersonRow(person: home) {
                OnvoButton(tr("crew.leave"), kind: .secondary, size: .small) { isLeaving = true }
            }
            if !hasPlus, !home.isBusiness { Hint(tr("crew.needsPlus")) }
        }
    }

    private func invitations(_ crew: Crew) -> some View {
        VStack(spacing: OnvoSpacing.md) {
            ForEach(crew.invitations) { leader in CrewOffer(leader: leader) { Task { await load() } } }
        }
    }

    /// The App Store sells presents here.
    private var canGift: Bool { !app.session.gifts.prices.isEmpty }
    private var hasPlus: Bool { membership.hasPlus || app.status?.user.plusActive == true }

    // MARK: Requests

    private func load() async {
        if crew.value == nil { crew.begin() }
        do { crew = .loaded(try await app.api.crew.read()) } catch { crew.finish(.failure(error)) }
    }

    private func change(_ request: @escaping () async throws -> Crew) {
        guard !isBusy else { return }
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                crew = .loaded(try await request())
                Haptics.play(.success)
                // The own picture and badge are on every screen.
                await app.refreshStatus()
            } catch {
                tell(error)
            }
        }
    }

    private func perform(_ request: () async throws -> Void) async {
        do { try await request() } catch { tell(error) }
        await load()
        await app.refreshStatus()
    }

    private func remove(_ person: Author) { Task { await perform { try await app.api.crew.remove(person.id) } } }

    private func tell(_ error: Error) {
        guard let error = APIError.shown(error) else { return }
        Haptics.play(.failure)
        app.toasts.error(FailureText(error, isOnline: NetworkStatus.shared.isOnline).message ?? tr("inbox.message.failed"))
    }
}
