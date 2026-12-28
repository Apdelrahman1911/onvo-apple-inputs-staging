import SwiftUI
import OnvoPlay

/// From the tap to the first frame of the game: what is being opened, how far it is, and a
/// way out that works at any moment.
struct PlayerLaunchView: View {
    let ui: PlayerUI
    let safeArea: PlayerGeometry.Insets
    /// Share of the download, when there is one.
    let progress: Double?
    @Environment(PlayCenter.self) private var play
    /// The percentage only helps when the download takes a while.
    @State private var showsPercent = false

    var body: some View {
        PlayerCurtain(ui: ui, safeArea: safeArea) {
            VStack(spacing: OnvoSpacing.md) {
                LaunchFace(ui: ui, progress: progress)
                if case .waiting(let wait) = ui.session.entry {
                    WaitStatus(wait: wait)
                } else {
                    Text(status)
                        .onvoFont(.meta)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(OnvoColor.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
        } actions: {
            OnvoButton(tr(ui.room == nil ? "common.cancel" : "player.bar.close"), kind: .glass) {
                if ui.session.entry.isBusy { ui.session.cancelEntry() }
                ui.close(play)
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            withOnvoAnimation { showsPercent = true }
        }
    }

    private var status: String {
        if let progress, showsPercent, progress < 1 {
            return tr("player.load.downloading", ["percent": Int(progress * 100)])
        }
        if ui.session.isSwitching { return tr("player.switch.status") }
        if case .entering(let creating) = ui.session.entry {
            return tr(creating ? "player.wait.creating" : "player.wait.joining")
        }
        return tr("player.load.opening")
    }
}

/// The game did not start or has stopped. There is always something to do about it.
struct PlayerFailureView: View {
    let ui: PlayerUI
    let safeArea: PlayerGeometry.Insets
    let failure: PlayFailure
    @Environment(PlayCenter.self) private var play
    @Environment(\.playerLinks) private var links

    var body: some View {
        PlayerCurtain(ui: ui, safeArea: safeArea) {
            VStack(spacing: OnvoSpacing.sm) {
                Icon(failure == .offline ? .offline : .alert, size: 28)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .accessibilityHidden(true)
                Text(tr(PlayerWords.failure(failure)))
                    .onvoFont(.body)
                    .foregroundStyle(OnvoColor.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        } actions: {
            VStack(spacing: OnvoSpacing.md) {
                switch FailureAction(failure) {
                case .reload: OnvoButton(tr("player.load.reload"), icon: .refresh, size: .large, fullWidth: true) { ui.session.reload() }
                case .retry: OnvoButton(tr("player.profile.retry"), icon: .refresh, size: .large, fullWidth: true) { ui.session.reload() }
                case .signIn: OnvoButton(tr("auth.login.submit"), size: .large, fullWidth: true, action: { links?.signIn() })
                case .room: OnvoButton(tr("player.entry.return"), icon: .door, size: .large, fullWidth: true) { links?.returnToRoom() }
                case nil: EmptyView()
                }
                OnvoButton(tr("player.bar.close"), kind: .glass, size: .large, fullWidth: true) { ui.close(play) }
            }
            .frame(maxWidth: 340)
        }
        .onAppear { AccessibilityNotification.Announcement(tr(PlayerWords.failure(failure))).post() }
    }
}

/// The host closed the room, or it ran out. Everybody who was in it sees this, with a room of their own as the way on.
struct RoomOverView: View {
    let ui: PlayerUI
    let safeArea: PlayerGeometry.Insets
    let ending: RoomEnding
    @Environment(PlayCenter.self) private var play

    var body: some View {
        PlayerCurtain(ui: ui, safeArea: safeArea) {
            VStack(spacing: OnvoSpacing.xs) {
                Text(tr("player.over.title")).onvoFont(.title2).foregroundStyle(OnvoColor.text)
                Text(reason).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        } actions: {
            VStack(spacing: OnvoSpacing.md) {
                OnvoButton(tr("player.over.host"), icon: .door, size: .large, fullWidth: true) { ui.session.panel = .room }
                OnvoButton(tr("player.bar.close"), kind: .glass, size: .large, fullWidth: true) { ui.close(play) }
            }
            .frame(maxWidth: 340)
        }
        .onAppear { AccessibilityNotification.Announcement(tr("player.over.title") + ". " + reason).post() }
    }

    private var reason: String {
        switch ending.reason {
        case "host_timeout": tr("player.over.hostGone")
        case "room_expired": tr("player.over.expired")
        default: tr(ending.wasMine ? "player.over.mine" : "player.over.closed")
        }
    }
}

/// Blurred art, the game and its creator. The same picture while starting, after a failure and when a room is over.
private struct PlayerCurtain<Status: View, Actions: View>: View {
    let ui: PlayerUI
    let safeArea: PlayerGeometry.Insets
    @ViewBuilder let status: () -> Status
    @ViewBuilder let actions: () -> Actions
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        ZStack {
            // The colors of the page the player comes from.
            CoverBackdrop(ui.game.cover, title: ui.title).id(ui.game.id).transition(.opacity)
            LinearGradient(colors: [.black.opacity(0.25), .black.opacity(0.92)], startPoint: .top, endPoint: .bottom)
            ViewThatFits(in: .vertical) {
                page
                ScrollView { page }
            }
            .padding(.top, max(OnvoSpacing.lg, safeArea.top))
            .padding(.bottom, max(OnvoSpacing.xl, safeArea.bottom))
            .padding(.horizontal, OnvoSpacing.xl + max(safeArea.left, safeArea.right))
        }
        // The room may go on with another game right here.
        .onvoAnimation(value: ui.game.id)
    }

    /// The brand at the top, the game in the middle, and the player with a way out at the bottom.
    /// Side by side in landscape.
    @ViewBuilder
    private var page: some View {
        if height == .compact {
            HStack(spacing: OnvoSpacing.xxl) {
                VStack(spacing: OnvoSpacing.lg) {
                    wordmark
                    game(width: 220)
                }
                state
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 0) {
                wordmark.padding(.top, OnvoSpacing.sm)
                Spacer(minLength: OnvoSpacing.xl)
                game(width: 320)
                Spacer(minLength: OnvoSpacing.xl)
                state
            }
            .frame(maxWidth: .infinity)
        }
    }

    // An image, so it reads the same in both directions.
    private var wordmark: some View {
        Image("OnvoWordmark")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(height: 40)
            .foregroundStyle(.white)
            .accessibilityHidden(true)
    }

    private func game(width: CGFloat) -> some View {
        VStack(spacing: OnvoSpacing.xl) {
            CoverImage(ui.game.cover, title: ui.title, radius: OnvoRadius.card)
                .frame(maxWidth: width)
                .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
                .id(ui.game.id)
                .transition(.opacity)
            VStack(spacing: OnvoSpacing.sm) {
                Text(verbatim: ui.title)
                    .onvoFont(height == .compact ? .title : .largeTitle)
                    .foregroundStyle(OnvoColor.text)
                    .accessibilityAddTraits(.isHeader)
                GameCreatorLine(game: ui.game, faceSize: 24)
                if let name = ui.session.invited?.name ?? ui.room?.name {
                    Text(verbatim: name)
                        .onvoFont(.callout, weight: .semibold)
                        .foregroundStyle(OnvoColor.text)
                }
                if ui.room == nil, let activity = ui.activity {
                    Text(verbatim: activity)
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textTertiary)
                }
            }
            .multilineTextAlignment(.center)
        }
    }

    private var state: some View {
        VStack(spacing: OnvoSpacing.xl) {
            status()
            actions()
        }
    }
}

/// Who is about to play, in a lemon ring that fills with the download and turns while the game starts.
private struct LaunchFace: View {
    let ui: PlayerUI
    let progress: Double?
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size: CGFloat = 60
    private static let line: CGFloat = 3

    var body: some View {
        face
            .padding(Self.line + 4)
            .background { Circle().inset(by: Self.line / 2).stroke(.white.opacity(0.16), lineWidth: Self.line) }
            .overlay { ring }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var face: some View {
        // Whoever enters unseen sees that here too.
        if let user = app.status?.user, app.isMember, !ui.entry.isAnonymous {
            Avatar(url: user.avatarUrl, name: user.displayName ?? user.username ?? "", size: Self.size)
        } else {
            GuestAvatar(size: Self.size)
        }
    }

    @ViewBuilder
    private var ring: some View {
        if let progress {
            arc(to: max(0.02, min(1, progress))).rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.25), value: progress)
        } else if reduceMotion {
            arc(to: 1).opacity(0.6)
        } else {
            TimelineView(.animation) { context in
                let turn = (context.date.timeIntervalSinceReferenceDate / 1.1).truncatingRemainder(dividingBy: 1)
                arc(to: 0.28).rotationEffect(.degrees(turn * 360))
            }
        }
    }

    private func arc(to end: Double) -> some View {
        Circle().inset(by: Self.line / 2).trim(from: 0, to: end)
            .stroke(OnvoColor.lemon, style: StrokeStyle(lineWidth: Self.line, lineCap: .round))
    }
}

/// A thin lemon line. It fills with the download and runs through while the game starts.
struct LaunchProgress: View {
    let value: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(.white.opacity(0.14))
            .frame(height: 3)
            .overlay {
                GeometryReader { proxy in
                    if let value {
                        Capsule()
                            .fill(OnvoColor.lemon)
                            .frame(width: max(3, proxy.size.width * min(1, max(0, value))))
                            .animation(.easeOut(duration: 0.25), value: value)
                    } else if reduceMotion {
                        Capsule().fill(OnvoColor.lemon.opacity(0.6))
                    } else {
                        runner(proxy.size.width)
                    }
                }
            }
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }

    private func runner(_ width: CGFloat) -> some View {
        Capsule()
            .fill(OnvoColor.lemon)
            .frame(width: width * 0.36)
            .phaseAnimator([false, true]) { line, isAtEnd in
                line.padding(.leading, isAtEnd ? width : -width * 0.36)
            } animation: { $0 ? .easeInOut(duration: 1.1) : nil }
    }
}
