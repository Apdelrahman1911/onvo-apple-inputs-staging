import SwiftUI
import AVKit
import OnvoPlay

/// Voice of the room in the sheet: how it is doing, the microphone, the channel and the output.
struct VoiceBox: View {
    let ui: PlayerUI
    let room: RoomSnapshot

    private var voice: VoiceModel { ui.session.voice }

    private var status: VoiceStatus {
        VoiceStatus(room: room, link: voice.link, mic: voice.mic, isInterrupted: voice.isInterrupted, isPaused: voice.isPaused)
    }

    var body: some View {
        if room.voiceAvailable {
            GroupedSection(isRaised: true) {
                header
                if let issue { note(issue) }
                if room.isAudible {
                    channel
                    output
                }
            }
            .onvoAnimation(OnvoMotion.control, value: status)
        } else if ui.offersPlus {
            InfoNote(tr(room.isHost ? "player.plus.inRoom" : ui.joinerVoiceKey), icon: .mic, tone: .highlight,
                     actionTitle: room.isHost ? tr("player.voice.explorePlus") : nil) {
                ui.session.panel = .plus
            }
        }
    }

    private var header: some View {
        AdaptiveRow(spacing: OnvoSpacing.md) {
            HStack(spacing: OnvoSpacing.md) {
                Icon(status == .live ? .mic : .waveform, filled: status == .live, size: 20)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(status == .live ? OnvoColor.onAction : OnvoColor.text)
                    .frame(width: 40, height: 40)
                    .background(status == .live ? OnvoColor.lemon : OnvoColor.fill, in: Circle())
                    .background { if status == .live { LevelRing(voice: voice) } }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("player.voice.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                    Text(status.text)
                        .onvoFont(.meta)
                        .foregroundStyle(status == .live ? OnvoColor.accent : OnvoColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            button
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, OnvoSpacing.sm)
    }

    @ViewBuilder
    private var button: some View {
        switch status {
        case .off, .reconnecting, .listenOnly, .interrupted: EmptyView()
        case .failed, .paused:
            OnvoButton(tr("player.voice.listen"), icon: .headphones, kind: .secondary, size: .small) { voice.retry() }
        case .live:
            OnvoButton(tr("player.voice.mute"), icon: .micOff, kind: .secondary, size: .small) { voice.toggleMic() }
        case .starting:
            OnvoButton(tr("common.cancel"), kind: .secondary, size: .small) { voice.toggleMic() }
        case .connecting, .micOff:
            if room.audience.canSpeak {
                OnvoButton(tr("player.voice.turnOn"), icon: .mic, size: .small, isLoading: voice.mic == .opening) { voice.toggleMic() }
            }
        }
    }

    private var issue: VoiceIssue? {
        if let issue = voice.micIssue { return issue }
        if case .failed(let issue) = status { return issue }
        return nil
    }

    private func note(_ issue: VoiceIssue) -> some View {
        InfoNote(tr(PlayerWords.voiceIssue(issue)), icon: .alert, tone: .danger,
                 // iOS asks for the microphone only once.
                 actionTitle: issue == .microphoneDenied ? tr("player.voice.openSettings") : nil) {
            voice.openMicrophoneSettings()
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, OnvoSpacing.sm)
    }

    @ViewBuilder
    private var channel: some View {
        if !room.audience.managed, room.channels.voice == .choice, let group = room.audience.group {
            OnvoRow(tr("player.channels.voice")) {
                Picker(tr("player.channels.voice"), selection: Binding(
                    get: { room.audience.voice ?? .room },
                    set: { ui.control.run("voice-channel", .selectVoice($0), haptic: .select) })) {
                    Text(tr("player.channels.room")).tag(RoomVoiceChannel.room)
                    Text(verbatim: group.label).tag(RoomVoiceChannel.group)
                }
                .labelsHidden()
                .disabled(ui.control.isBusy("voice-channel"))
            }
        } else if room.audience.managed || room.channels.voice != .room {
            OnvoRow(tr("player.channels.voice"), value: channelName)
        }
    }

    private var channelName: String {
        switch room.audience.voice {
        case .room: tr("player.channels.room")
        case .group: room.audience.group?.label ?? tr("player.channels.group")
        case nil: tr("player.channels.noVoice")
        }
    }

    private var output: some View {
        OnvoRow(tr("player.voice.output"), icon: .speaker, value: voice.output ?? tr("player.voice.systemDefault")) {
            RoutePicker().frame(width: OnvoSize.touch, height: OnvoSize.touch)
        }
    }
}

private extension VoiceStatus {
    @MainActor var text: String {
        switch self {
        case .off: tr("player.voice.off")
        case .reconnecting: tr("player.voice.reconnecting")
        case .failed, .paused: tr("player.voice.offline")
        case .connecting: tr("player.voice.connecting")
        case .listenOnly: tr("player.voice.listenOnly")
        case .live: tr("player.voice.micOn")
        case .starting: tr("player.voice.starting")
        case .micOff: tr("player.voice.micOff")
        case .interrupted: tr("player.voice.call")
        }
    }
}

/// The system's own list of speakers and headphones.
private struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.activeTintColor = UIColor(OnvoColor.lemon)
        view.tintColor = .white
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
