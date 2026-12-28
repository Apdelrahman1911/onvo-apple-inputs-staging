import SwiftUI
import OnvoPlay

/// The one line under the controls: a release, an absent host, a room that ended, a wait,
/// or a short message. Only the ones with buttons take touches.
struct PlayerBannerView: View {
    let ui: PlayerUI

    private var session: PlaySession { ui.session }

    private var banner: PlayerBanner? {
        // The sheet shows waiting and messages itself.
        let isOpen = session.panel != nil
        return PlayerBanner(release: session.release,
                            hostReturn: isOpen && session.hostReturn?.isMine == true ? nil : session.hostReturn,
                            ending: isOpen || session.ending == ui.dismissedEnding ? nil : session.ending,
                            entry: isOpen ? .idle : session.entry,
                            notice: isOpen ? nil : session.notice)
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let banner {
                content(banner)
                    .onvoFont(.meta, weight: .semibold)
                    .foregroundStyle(.white)
                    .transition(.opacity.combined(with: .offset(y: -10)))
            }
        }
        .onvoAnimation(OnvoMotion.control, value: banner)
    }

    @ViewBuilder
    private func content(_ banner: PlayerBanner) -> some View {
        switch banner {
        case .release(let release): ReleaseBanner(session: session, release: release, isInRoom: ui.room != nil)
        case .ownRoom(let hostReturn): OwnRoomBanner(session: session, hostReturn: hostReturn)
        case .hostAway(let hostReturn):
            BannerCapsule(icon: .hourglass) {
                CountedLine(text: tr("player.host.away"), deadline: hostReturn.deadline)
            }
            .allowsHitTesting(false)
        case .ending(let ending): EndingBanner(session: session, ending: ending) { ui.dismissedEnding = ending }
        case .waiting(let entry): WaitingBanner(ui: ui, entry: entry)
        case .notice(let notice):
            BannerCapsule(icon: notice.icon, tint: notice.tint) {
                Text(verbatim: notice.text).lineLimit(4)
                if let action = notice.action {
                    OnvoButton(action.title, size: .small) {
                        session.notices.dismiss()
                        action.run()
                    }
                    .fixedSize()
                }
            }
            .allowsHitTesting(notice.action != nil)
            .id(notice.id)
        }
    }
}

private extension PlayNotice {
    var tint: Color {
        switch tone {
        case .info: .white
        case .good: OnvoColor.lemon
        case .bad: OnvoColor.danger
        }
    }
}

/// Dark glass that keeps small text readable over any game.
private struct BannerCapsule<Content: View>: View {
    var icon: OnvoIcon?
    var tint: Color = OnvoColor.lemon
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) {
            if let icon { Icon(icon, filled: true, size: 18).foregroundStyle(tint).accessibilityHidden(true) }
            content
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
        .glass(.tinted(.black), in: RoundedRectangle.onvo(22))
        .accessibilityElement(children: .contain)
    }
}

/// A sentence that ends in a running time.
struct CountedLine: View {
    let text: String
    let deadline: Date

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(text).fixedSize(horizontal: false, vertical: true)
            CountdownText(deadline: deadline).foregroundStyle(OnvoColor.accent)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ReleaseBanner: View {
    let session: PlaySession
    let release: ReleaseNotice
    let isInRoom: Bool

    var body: some View {
        BannerCapsule(icon: .rocket) {
            if let reloadAt = release.reloadAt {
                VStack(alignment: .leading, spacing: 2) {
                    CountdownText(deadline: Date(timeIntervalSince1970: reloadAt / 1000), limit: 15) {
                        tr("player.release.countdown", ["seconds": $0])
                    }
                    if isInRoom { Text(tr("player.release.rejoin")).foregroundStyle(OnvoColor.textSecondary) }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { text; buttons }
                    VStack(alignment: .leading, spacing: 8) { text; buttons }
                }
            }
        }
    }

    private var text: some View { Text(tr("player.release.available", ["version": release.version])) }

    private var buttons: some View {
        HStack(spacing: 4) {
            OnvoButton(tr("player.load.reload"), size: .small) { session.reload() }
            OnvoButton(tr("player.release.later"), kind: .plain, size: .small) { session.dismissRelease() }
        }
        .fixedSize()
    }
}

/// The player hosted this room and left it. It waits a minute for them.
private struct OwnRoomBanner: View {
    let session: PlaySession
    let hostReturn: HostReturn

    var body: some View {
        BannerCapsule(icon: .door) {
            CountedLine(text: tr("player.host.yours"), deadline: hostReturn.deadline)
            OnvoButton(tr("player.entry.return"), size: .small, isLoading: session.entry.isBusy) {
                session.joinRoom(hostReturn.roomID)
            }
            .fixedSize()
        }
    }
}

private struct EndingBanner: View {
    let session: PlaySession
    let ending: RoomEnding
    let dismiss: () -> Void

    var body: some View {
        BannerCapsule(icon: .door, tint: .white) {
            Text(tr(PlayerWords.ending(ending.reason))).fixedSize(horizontal: false, vertical: true)
            if PlayerWords.canRejoin(after: ending.reason) {
                OnvoButton(tr("player.closed.rejoin"), size: .small, isLoading: session.entry.isBusy) {
                    session.joinRoom(ending.roomID)
                }
                .fixedSize()
                // Messages without a way back leave by themselves.
                IconButton(.close, label: tr("common.close"), size: 30, action: dismiss).padding(.vertical, -8)
            }
        }
    }
}

/// Waiting goes on while the player plays. A tap shows the details.
private struct WaitingBanner: View {
    let ui: PlayerUI
    let entry: RoomEntryState

    var body: some View {
        BannerCapsule {
            Button { ui.session.panel = .room } label: {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(OnvoColor.lemon)
                    Text(WaitText(entry).title).lineLimit(1)
                    if case .waiting(.approval(let expiresAt)) = entry {
                        CountdownText(deadline: expiresAt).foregroundStyle(OnvoColor.lemon)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            IconButton(.close, label: tr("player.wait.cancel"), size: 30) { ui.session.cancelEntry() }
                .padding(.vertical, -8)
        }
    }
}
