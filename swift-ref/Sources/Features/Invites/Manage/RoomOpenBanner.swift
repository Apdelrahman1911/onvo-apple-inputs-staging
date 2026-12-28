import OnvoPlay
import SwiftUI

extension View {
    /// Mount once, above the tabs. Says that the room of an answered invitation is open, and
    /// gives a room that was opened for an invitation or a chat to whoever waits for it.
    func roomOpenBanner() -> some View { modifier(RoomNews()) }
}

private struct RoomNews: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(PlayCenter.self) private var play
    @Environment(InviteBoard.self) private var invites
    @Environment(RoomBoard.self) private var rooms
    @Environment(LiveUpdates.self) private var live
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.scenePhase) private var phase

    private struct Watch: Equatable {
        let account: String?
        let isActive: Bool
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let opened = invites.opened.first, showsBanner {
                    RoomOpenBanner(opened: opened, join: { join(opened) }, close: { invites.showed(opened) })
                        .id(opened.id)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .onvoAnimation(OnvoMotion.layout, value: showsBanner ? invites.opened.first?.id : nil)
            .task(id: Watch(account: app.status?.user.id, isActive: phase == .active)) { await watch() }
            .onChange(of: invites.opened.first, initial: true) { _, opened in if let opened { tell(opened) } }
            .onChange(of: hosted, initial: true) { _, room in remember(room) }
            .onChange(of: arrival, initial: true) { old, new in arrivalChanged(from: old, to: new) }
            .onChange(of: invites.errandResult) { _, result in if let result { tell(result) } }
            .onChange(of: router.sheet?.id) { _, sheet in if sheet == nil { creationClosed() } }
            .onChange(of: play.session?.id) { _, session in if session == nil { invites.dropErrand() } }
    }

    // MARK: Own rooms

    /// The room this device hosts. The service has no list of them, and a forgotten one stands
    /// in the way of the next.
    private var hosted: OpenedRoom? {
        guard app.isMember, let session = play.session, let room = session.room, room.isHost, room.status != .closed else { return nil }
        return OpenedRoom(id: room.id, game: session.game.id, name: room.name, openedAt: .distantPast)
    }

    private func remember(_ room: OpenedRoom?) {
        guard let room, let account = app.status?.user.id else { return }
        rooms.opened.restore(for: account)
        rooms.opened.remember(OpenedRoom(id: room.id, game: room.game, name: room.name, openedAt: .now))
    }

    // MARK: Answered invitations

    private func watch() async {
        guard phase == .active, let account = app.status?.user.id else { return }
        rooms.opened.restore(for: account)
        invites.resume(account: account)
        await invites.checkAnswered()
        for await _ in live.changes(of: .notifications) { await invites.checkAnswered(isNews: true) }
    }

    /// A sheet would hide the banner. The messages of the app lie above everything.
    private var showsBanner: Bool { play.stage != .fullScreen && router.sheet == nil && router.story == nil }

    private func tell(_ opened: InviteBoard.Opened) {
        Haptics.play(.success)
        if play.stage == .fullScreen {
            play.session?.notice = PlayNotice(text: opened.message, icon: .door, tone: .good,
                                                action: PlayNotice.Action(title: tr("rooms.join")) { join(opened) })
            invites.showed(opened)
        } else if showsBanner {
            AccessibilityNotification.Announcement(opened.message).post()
        } else {
            let action = Toast.Action(title: tr("rooms.join")) { join(opened) }
            toasts.show(Toast(title: opened.message, detail: opened.invite.title, icon: .door, action: action))
            invites.showed(opened)
        }
    }

    private func join(_ opened: InviteBoard.Opened) {
        invites.showed(opened)
        let game = invites.games.game(opened.invite.game).map { GameTarget($0) } ?? GameTarget(id: opened.invite.game)
        router.present(.roomPreview(RoomTarget(id: opened.room, game: game)))
    }

    // MARK: Rooms for somebody

    /// The new room, as soon as this device sits in it as its host.
    private var arrival: RoomErrand.Arrival? {
        guard let errand = invites.errand, let session = play.session, session.game.id == errand.game,
              let room = session.room, room.isHost, room.status != .closed, room.id != errand.knownRoom else { return nil }
        return RoomErrand.Arrival(room: room.id, isListed: room.listing.listed, title: session.game.title)
    }

    private func arrivalChanged(from old: RoomErrand.Arrival?, to new: RoomErrand.Arrival?) {
        if let new, let errand = invites.errand {
            guard invites.errandTask == nil else { return }
            if errand.needsPublicRoom {
                play.session?.notice = PlayNotice(text: tr("stories.invite.opening"), icon: .door)
            }
            invites.arrived(new, for: errand)
        } else if old != nil, invites.errandTask != nil, play.session?.room == nil {
            invites.dropErrand()
        }
    }

    private func tell(_ result: RoomErrand.Result) {
        invites.errandResult = nil
        switch result {
        case .done(let errand):
            let text = switch errand.purpose {
            case .invite: tr("invite.manage.attached")
            case .chat(_, let name): tr("invite.sentTo", ["name": name])
            }
            Haptics.play(.success)
            if play.stage == .fullScreen {
                play.session?.notice = PlayNotice(text: text, icon: .checkCircle, tone: .good)
            } else {
                toasts.success(text)
            }
        case .failed(let errand, let arrival, let problem):
            // A new release ends the invitation. Trying again can not help.
            guard problem != .outdated else { return toasts.error(tr("invite.manage.release")) }
            let text = switch errand.purpose {
            case .invite(.story): tr("stories.invite.attachError")
            case .invite(.message): tr("invite.manage.failed")
            case .chat: tr("invite.failed")
            }
            toasts.show(Toast(title: text, style: .error, action: Toast.Action(title: tr("stories.viewer.retry")) {
                invites.arrived(arrival, for: errand)
            }))
        }
    }

    /// The sheet closes when the room is on its way, and also when somebody changed their mind.
    private func creationClosed() {
        guard let errand = invites.errand, invites.errandTask == nil else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            let isUnderway = play.pendingSwitch?.game.id == errand.game || play.session.map {
                $0.game.id == errand.game && ($0.entry.isBusy || ($0.room != nil && $0.room?.id != errand.knownRoom))
            } ?? false
            if invites.errand == errand, invites.errandTask == nil, router.sheet == nil, !isUnderway { invites.dropErrand() }
        }
    }
}

private extension InviteBoard.Opened {
    @MainActor var message: String {
        guard let host = invite.host else { return PlayerText.line(tr("rooms.state.open"), invite.title) }
        return tr("invite.opened", ["name": host.name])
    }
}

/// The host's face, what happened, and the way in. It stays for eight seconds.
private struct RoomOpenBanner: View {
    let opened: InviteBoard.Opened
    let join: () -> Void
    let close: () -> Void
    @GestureState(resetTransaction: Transaction(animation: OnvoMotion.control)) private var drag: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.md)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        layout {
            HStack(spacing: OnvoSpacing.md) {
                if let host = opened.invite.host { Avatar(url: host.avatar, name: host.name, size: 40, isLive: true) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: opened.message).onvoFont(.label).foregroundStyle(OnvoColor.text).lineLimit(3)
                    if opened.invite.host != nil {
                        Text(verbatim: opened.invite.title).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            // Solid, because glass does not go on glass.
            OnvoButton(tr("rooms.join"), size: .small, action: join).touchHeight(from: 34)
        }
        .padding(OnvoSpacing.md)
        .glass(.regular, in: RoundedRectangle.onvo(OnvoRadius.card), interactive: true)
        .frame(maxWidth: 460)
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, OnvoSpacing.xs)
        .offset(y: min(drag, 0))
        .gesture(DragGesture(minimumDistance: 8).updating($drag) { value, drag, _ in drag = value.translation.height }
            .onEnded { if $0.translation.height < -20 || $0.predictedEndTranslation.height < -60 { close() } })
        .accessibilityAction(.escape, close)
        .task {
            // Finding the button takes longer with VoiceOver and Switch Control.
            let stay: Double = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning ? 30 : 8
            if (try? await Task.sleep(for: .seconds(stay))) != nil { close() }
        }
    }
}
