import SwiftUI
import OnvoPlay

/// The minimized game or its room above the tab bar. The shell gives it the surface: the
/// system's accessory from iOS 26, a glass capsule before.
struct NowPlayingBar: View {
    @Environment(PlayCenter.self) private var play

    var body: some View {
        // The bar stays for the length of the animation that takes it away.
        if let session = play.session { NowPlayingContent(session: session).id(session.id) }
    }
}

private struct NowPlayingContent: View {
    let session: PlaySession
    @State private var asksToClose = false
    @State private var isInline = false
    @Environment(PlayCenter.self) private var play
    @Environment(\.playerOrigins) private var origins

    private var room: RoomSnapshot? { session.room }
    private var title: String { PlayerText.title(of: session.game) }

    var body: some View {
        HStack(spacing: 0) {
            Button { play.expand() } label: {
                HStack(spacing: 10) {
                    cover
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: room.map { $0.listing.name } ?? title)
                            .onvoFont(.label)
                            .foregroundStyle(OnvoColor.text)
                            .lineLimit(1)
                        if !isInline { DockStatus(session: session, room: room) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, 8)
                .frame(minHeight: OnvoSize.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityElement(children: .combine)
            .accessibilityHint(tr("player.dock.open"))
            buttons
        }
        .frame(height: isInline ? nil : 52)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .simultaneousGesture(DragGesture(minimumDistance: 14).onEnded { value in
            if value.translation.height < -24 { play.expand() }
        })
        .modifier(PlacementReader(isInline: $isInline))
        .modifier(CloseGameDialog(session: session, isPresented: $asksToClose))
        .contextMenu {
            Button { play.expand() } label: { Label(tr("player.dock.open"), onvo: .expand) }
            if session.isOnline {
                Button { session.panel = .room } label: { Label(tr("player.bar.people"), onvo: .people) }
            }
            if room != nil {
                Button { session.leaveRoom() } label: { Label(tr("player.room.leave"), onvo: .door) }
            }
            DangerButton(tr("player.bar.close"), onvo: .close, action: close)
        }
    }

    private var cover: some View {
        PlayerThumbnail(game: session.game, title: title, size: isInline ? 28 : 36)
            .overlay(alignment: .topTrailing) {
                if requests > 0, isInline {
                    CountBadge(requests).padding(.top, -6).padding(.trailing, -6)
                } else if session.chat.unread > 0 {
                    UnreadDot().padding(-3)
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { origins.setBar($0) }
    }

    @ViewBuilder
    private var buttons: some View {
        if session.entry.isBusy {
            IconButton(.close, label: tr("player.wait.cancel")) { session.cancelEntry() }
        } else {
            if let hostReturn = session.hostReturn, hostReturn.isMine, !isInline {
                OnvoButton(tr("player.entry.return"), size: .small) { session.joinRoom(hostReturn.roomID) }
                    .fixedSize()
            }
            if let ending = session.ending, PlayerWords.canRejoin(after: ending.reason), !isInline {
                OnvoButton(tr("player.closed.rejoin"), size: .small) { session.joinRoom(ending.roomID) }
                    .fixedSize()
            }
            if room != nil, !isInline { people }
            if room?.isAudible == true {
                MicButton(state: MicState(room: room, mic: session.voice.mic, offersPlus: false),
                          voice: session.voice, idleColor: OnvoColor.text) { session.voice.toggleMic() }
            }
            // Also in the collapsed bar: there is no other way to end the game in sight.
            IconButton(.close, label: tr("player.bar.close"), action: close)
        }
    }

    /// Everything about the room, over whatever is open in the app. The game stays small.
    private var people: some View {
        IconButton(.people, label: tr("player.bar.people")) { session.panel = .room }
            .overlay(alignment: .topTrailing) {
                if requests > 0 {
                    CountBadge(requests).padding(.top, 2).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .accessibilityValue(requests > 0 ? "\(tr("player.room.requests")): \(requests)" : "")
    }

    private var requests: Int { room?.requests.count ?? 0 }

    /// Alone nothing is lost. A room asks first.
    private func close() {
        if room == nil { play.close() } else { asksToClose = true }
    }
}

/// The second line: whatever needs attention, then what just happened, then the people.
/// Nothing else shows the messages of a game that is out of sight.
private struct DockStatus: View {
    let session: PlaySession
    let room: RoomSnapshot?

    var body: some View {
        content
            .onvoFont(.caption)
            .foregroundStyle(OnvoColor.textSecondary)
            .lineLimit(1)
            .onvoAnimation(OnvoMotion.fade, value: talking)
    }

    /// Somebody else who talks and is heard. The own voice shows at the microphone.
    private var talking: String? {
        guard let room else { return nil }
        let heard = session.voice.speaking.subtracting(session.voice.silenced).subtracting([room.selfID])
        // The order of the seats, so that the name does not jump when two talk at once.
        return room.seats.first { heard.contains($0.id) }.map { session.name(of: $0.id) }
    }

    @ViewBuilder
    private var content: some View {
        if let reloadAt = session.release?.reloadAt {
            CountdownText(deadline: PlayTime.date(reloadAt), limit: 15) { tr("player.release.countdown", ["seconds": $0]) }
                .foregroundStyle(OnvoColor.accent)
        } else if let hostReturn = session.hostReturn {
            HStack(spacing: 5) {
                Text(tr(hostReturn.isMine ? "player.host.yours" : "player.host.away"))
                CountdownText(deadline: hostReturn.deadline).foregroundStyle(OnvoColor.accent)
            }
        } else if session.entry.isBusy {
            Text(WaitText(session.entry).title)
        } else if case .failed(let failure) = session.phase {
            Text(tr(PlayerWords.failure(failure)))
        } else if let notice = session.notice {
            Text(verbatim: notice.text).foregroundStyle(notice.tone == .bad ? OnvoColor.danger : OnvoColor.text)
        } else if let room {
            if room.status == .reconnecting {
                Text(tr("player.presence.reconnecting"))
            } else if let talking {
                HStack(spacing: 5) {
                    VoiceBars().foregroundStyle(OnvoColor.accent)
                    Text(tr("player.dock.talking", ["name": talking])).foregroundStyle(OnvoColor.text)
                }
                .transition(.opacity)
            } else {
                Text(tr("player.dock.people", ["count": room.connectedPlayers])).transition(.opacity)
            }
        } else if let ending = session.ending {
            Text(tr(PlayerWords.ending(ending.reason)))
        } else {
            Text(verbatim: PlayerText.line(tr("player.presence.solo"), tr("player.dock.paused")))
        }
    }
}

/// Inside the collapsed tab bar there is only room for one line.
private struct PlacementReader: ViewModifier {
    @Binding var isInline: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { content.background { PlacementProbe(isInline: $isInline) } } else { content }
        #else
        content
        #endif
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
private struct PlacementProbe: View {
    @Binding var isInline: Bool
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        Color.clear
            .onChange(of: placement == .inline, initial: true) { isInline = $1 }
            .accessibilityHidden(true)
    }
}
#endif
