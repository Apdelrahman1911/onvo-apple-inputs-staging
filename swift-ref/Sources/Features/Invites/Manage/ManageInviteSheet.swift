import SwiftUI

/// What the sender of an invitation can do: open a room for it, give it one that is already
/// open, or end it.
struct ManageInviteSheet: View {
    let ref: GameRef
    let title: String
    let source: InviteSource
    /// Work for when this sheet is gone, because it opens another one.
    let onLeave: (@escaping () -> Void) -> Void

    @Environment(InviteBoard.self) private var invites
    @Environment(RoomBoard.self) private var rooms
    @Environment(PlayCenter.self) private var play
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var showsRooms = false
    @State private var attaching: String?
    @State private var asksToCancel = false
    @State private var isCancelling = false
    @State private var problem: AttachProblem?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title, subtitle: InviteText.interest(invite?.count ?? 0))
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                    introduction
                    if problem != .outdated {
                        actions
                        if showsRooms { openRooms.transition(.opacity) }
                    }
                    cancelButton
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
                .readableWidth()
            }
        }
        .background(OnvoColor.sheet)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isBusy)
        .onvoAnimation(OnvoMotion.layout, value: showsRooms)
        .onvoAnimation(OnvoMotion.control, value: problem)
        .whileVisible(every: RoomPace.step) {
            await rooms.refresh(ref.id)
            await invites.follow(source)
        }
    }

    private var invite: RoomInvite? { invites.invites[source]?.value }
    private var current: String? { invite?.roomId }
    private var isStory: Bool { if case .story = source { true } else { false } }
    private var isBusy: Bool { attaching != nil || isCancelling }

    /// The room that was given to the invitation is over, so nobody can join.
    private var hasLostRoom: Bool {
        guard ref.room != nil, invite?.roomId == nil, let list = rooms.rooms[ref.id]?.value else { return false }
        return !list.contains { $0.id == ref.room }
    }

    // MARK: Parts

    private var introduction: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Text(tr("invite.manage.body")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            if let problem {
                InfoNote(text(for: problem), icon: .alert, tone: .danger)
            } else if hasLostRoom, isStory {
                InfoNote(tr("stories.invite.roomEnded"), icon: .clock, tone: .warning)
            } else if current == nil, ref.room == nil {
                InfoNote(tr(invite?.count == 0 && isStory ? "stories.invite.nobodyYet" : "invite.manage.notify"), icon: .bell)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        VStack(spacing: OnvoSpacing.md) {
            OnvoButton(tr("invite.manage.start"), icon: .plus, size: .large, fullWidth: true, action: start)
            OnvoButton(tr(current == nil ? "invite.manage.choose" : "invite.manage.replace"), icon: .door, kind: .secondary, fullWidth: true) {
                showsRooms.toggle()
            }
            .accessibilityAddTraits(showsRooms ? .isSelected : [])
        }
        .disabled(isBusy)
    }

    @ViewBuilder
    private var openRooms: some View {
        switch rooms.rooms[ref.id] ?? .idle {
        case .idle, .loading:
            SkeletonList(3) { SkeletonRow(avatar: 0) }.padding(.horizontal, -OnvoSpacing.page)
        case .failed(let error):
            InlineErrorState(error: error) { Task { await rooms.refresh(ref.id) } }
        case .loaded(let list):
            let list = choices(list)
            if list.isEmpty {
                Text(tr("invite.manage.none")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, OnvoSpacing.lg)
            } else {
                GroupedSection(footer: isStory ? tr("stories.invite.publicOnly") : nil, isRaised: true) {
                    ForEach(list) { room in
                        OpenRoomRow(room: room, isCurrent: room.id == current, isLoading: room.id == attaching) { attach(room) }
                            .disabled(isBusy && room.id != attaching)
                    }
                }
            }
        }
    }

    private var cancelButton: some View {
        OnvoButton(tr("invite.manage.cancel"), kind: .destructive, fullWidth: true, isLoading: isCancelling) { asksToCancel = true }
            .disabled(isBusy)
            .confirmationDialog(tr("invite.manage.cancel.ask"), isPresented: $asksToCancel, titleVisibility: .visible) {
                Button(tr("invite.manage.cancel"), role: .destructive, action: cancel)
                Button(tr("invite.manage.keep"), role: .cancel) {}
            } message: {
                Text(tr(isStory ? "stories.invite.cancelBody" : "invite.manage.cancel.body"))
            }
    }

    /// Rooms that people can enter, the one on the invitation first even when it filled up.
    private func choices(_ list: [Room]) -> [Room] {
        let open = list.filter { $0.id == current || $0.hasOpenSeat }
        return open.filter { $0.id == current } + open.filter { $0.id != current }
    }

    private func text(for problem: AttachProblem) -> String {
        switch problem {
        case .roomClosed: tr("stories.invite.roomClosed")
        case .outdated: tr("invite.manage.release")
        case .failed: tr("invite.manage.failed")
        }
    }

    // MARK: Actions

    private func start() {
        let target = invites.games.game(ref.id).map { GameTarget($0) } ?? GameTarget(id: ref.id)
        let errand = RoomErrand(purpose: .invite(source), game: ref.id, knownRoom: play.session?.room?.id)
        onLeave { [invites, router] in
            invites.begin(errand)
            router.present(.createRoom(target))
        }
        dismiss()
    }

    private func attach(_ room: Room) {
        guard room.id != current else { return dismiss() }
        attaching = room.id
        problem = nil
        Task {
            defer { attaching = nil }
            do throws(AttachProblem) {
                try await invites.attach(room.id, to: source)
                finish(tr(isStory ? "stories.invite.changed" : "invite.manage.attached"))
            } catch {
                fail(error)
            }
        }
    }

    private func cancel() {
        isCancelling = true
        problem = nil
        Task {
            defer { isCancelling = false }
            do throws(AttachProblem) {
                try await invites.cancel(source)
                finish(tr("invite.manage.cancelled"))
            } catch {
                fail(error)
            }
        }
    }

    private func finish(_ message: String) {
        Haptics.play(.success)
        toasts.success(message)
        dismiss()
    }

    private func fail(_ error: AttachProblem) {
        Haptics.play(.failure)
        problem = error
        if error == .roomClosed { Task { await rooms.refresh(ref.id) } }
    }
}

/// One open room to put on the invitation.
struct OpenRoomRow: View {
    let room: Room
    var isCurrent = false
    var isLoading = false
    let choose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.xs)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        Button(action: choose) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: room.name).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text).lineLimit(2)
                    if let condition {
                        HStack(spacing: 5) {
                            Icon(room.requiresCode ? .key : .hand, size: 14)
                            Text(condition).onvoFont(.meta)
                        }
                        .foregroundStyle(OnvoColor.textSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                SeatMeter(used: room.occupied, total: room.capacity)
                if isLoading {
                    ProgressView().controlSize(.small)
                } else if isCurrent {
                    Icon(.checkCircle, filled: true, size: 22).foregroundStyle(OnvoColor.accent)
                }
            }
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.vertical, OnvoSpacing.md)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .disabled(isLoading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
    }

    private var condition: String? {
        if room.requiresCode { return tr("inbox.picker.code") }
        return room.requiresApproval ? tr("inbox.picker.approval") : nil
    }
}

#if DEBUG
#Preview("Manage invite") {
    if let game = RoomSamples.game {
        Color.clear.sheet(isPresented: .constant(true)) {
            ManageInviteSheet(ref: GameRef(game, kind: .invite), title: game.title, source: .message("1")) { _ in }.roomPreviewSetting()
        }
    }
}
#endif
