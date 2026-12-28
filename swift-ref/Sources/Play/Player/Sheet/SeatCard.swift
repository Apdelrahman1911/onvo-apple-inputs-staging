import SwiftUI
import OnvoPlay

/// The person behind a seat, for guests and for those who hide in this room. It asks for the page without the
/// account, so that nothing tells who was looking. Everybody else gets the real profile.
struct SeatCard: View {
    let ui: PlayerUI
    let seat: String
    let onClose: () -> Void
    @State private var profile: LoadState<Profile> = .loading
    @State private var report: PlayerReport?
    @State private var confirming: SeatConfirmation?
    @State private var page: SeatPage?
    @Environment(AppModel.self) private var model

    private var session: PlaySession { ui.session }
    private var person: RoomPerson? { session.people[seat] }
    private var isBlocked: Bool { session.chat.blockedSeats.contains(seat) }
    private var isMe: Bool { seat == ui.room?.selfID }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("player.profile.title"), onClose: onClose) {
                if ui.back != nil {
                    IconButton(.chevronLeft, label: tr("player.a11y.back"), surface: .fill, size: 34) { ui.goBack() }
                }
            } trailing: {}
            if let person {
                PanelPage { content(person) }.commandError(ui.control)
            } else {
                ScrollView { EmptyState(icon: .person, title: tr("player.profile.unavailable")) }
            }
        }
        .task { await load() }
        // They left the room, or hid themselves.
        .onChange(of: person == nil) { if $1 { ui.goBack() } }
        .modifier(SeatDialogs(confirming: $confirming, ui: ui))
        .playerReport($report, session: session)
        .seatPage($page, ui: ui)
    }

    @ViewBuilder
    private func content(_ person: RoomPerson) -> some View {
        VStack(spacing: OnvoSpacing.md) {
            Avatar(url: person.avatarUrl, name: person.name, size: 92)
            VStack(spacing: 3) {
                MemberName(person.name, badges: person.badgeMarks, style: .title, wraps: true)
                    .foregroundStyle(OnvoColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: OnvoFormat.leftToRight("@\(person.username)")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            }
            details
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        Hint(tr("player.profile.hiddenNote"), icon: .incognito)
        if let member = ui.room?.member(seat) { roomActions(member) }
        if !isMe {
            OnvoButton(tr("player.profile.report"), icon: .flag, kind: .plain, fullWidth: true) { report = .player(id: person.id) }
        }
    }

    @ViewBuilder
    private var details: some View {
        switch profile {
        case .idle, .loading: SkeletonLine(width: 200).skeleton()
        case .failed:
            VStack(spacing: OnvoSpacing.sm) {
                Text(tr("player.profile.failed")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                OnvoButton(tr("player.profile.retry"), icon: .refresh, kind: .secondary, size: .small) { await load() }
            }
        case .loaded(let profile):
            if !isBlocked, let bio = profile.bio, !bio.isEmpty {
                Text(verbatim: bio).onvoFont(.callout).foregroundStyle(OnvoColor.text).lineLimit(4)
            }
        }
    }

    @ViewBuilder
    private func roomActions(_ member: RoomMember) -> some View {
        if let room = ui.room {
            let actions = SeatActions(seat: member, in: room, hasProfile: false, isBlocked: isBlocked)
            if !actions.isEmpty {
                Menu {
                    SeatMenu(ui: ui, seat: member, actions: actions, name: session.name(of: seat),
                             confirm: { confirming = $0 }, open: { page = $0 })
                } label: {
                    OnvoButtonLabel(tr("player.member.manage", ["name": session.name(of: seat)]), icon: .sliders)
                }
                .buttonStyle(.onvo(.secondary, fullWidth: true))
            }
        }
    }

    private func load() async {
        guard let person else { return }
        profile = .loading
        do {
            profile = .loaded(try await model.api.client.request(.get("users/\(person.id)", auth: .none)))
        } catch {
            if let error = APIError.shown(error) { profile = .failed(error) }
        }
    }
}
