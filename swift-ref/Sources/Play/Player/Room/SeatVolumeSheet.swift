import SwiftUI
import OnvoPlay

/// How loud one person is for this player, from nothing to twice as loud. It changes while the
/// person talks, so the ring around the face shows who is heard.
struct SeatVolumeSheet: View {
    let ui: PlayerUI
    let seat: String
    @Environment(\.dismiss) private var dismiss

    /// A step that can be heard. Finer ones only cost work in the audio engine.
    private static let step = 0.05

    private var voice: VoiceModel { ui.session.voice }
    private var name: String { ui.session.name(of: seat) }
    private var volume: Double { voice.volume(of: seat) }
    private var percent: String { "\u{2066}\(Int((volume * 100).rounded()))%\u{2069}" }
    private var isHere: Bool { ui.room?.isAudible == true && ui.room?.member(seat) != nil }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("player.member.volume", ["name": name]))
            PanelPage {
                VStack(spacing: OnvoSpacing.md) {
                    SeatFace(seat: ui.room?.member(seat), person: ui.session.people[seat], name: name, size: 72)
                        .background { SpeakingRing(voice: voice, seat: seat) }
                    Text(verbatim: percent)
                        .onvoFont(.title)
                        .monospacedDigit()
                        .foregroundStyle(OnvoColor.text)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
                HStack(spacing: OnvoSpacing.md) {
                    Icon(.speakerOff, size: 20).accessibilityHidden(true)
                    Slider(value: Binding(get: { volume }, set: { voice.setVolume($0, of: seat) }),
                           in: VoiceDriver.volumeRange, step: Self.step) {
                        Text(tr("player.member.volume", ["name": name]))
                    }
                    .tint(OnvoColor.lemon)
                    .accessibilityValue(percent)
                    Icon(.speaker, size: 20).accessibilityHidden(true)
                }
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(minHeight: OnvoSize.touch)
                VStack(spacing: OnvoSpacing.md) {
                    Hint(tr("player.member.volumeNote"))
                    OnvoButton(tr("player.member.volumeReset"), kind: .secondary, fullWidth: true) { voice.setVolume(1, of: seat) }
                        .disabled(volume == 1)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
        // They left, or the room has no voice any more.
        .onChange(of: isHere) { if !$1 { dismiss() } }
    }
}

/// What the menu of a seat opens on a sheet of its own.
enum SeatPage: Identifiable, Hashable {
    case permissions(String)
    case volume(String)

    var id: Self { self }
}

extension View {
    func seatPage(_ page: Binding<SeatPage?>, ui: PlayerUI) -> some View {
        sheet(item: page) { page in
            switch page {
            case .permissions(let seat): ModeratorPermissions(ui: ui, seatID: seat)
            case .volume(let seat): SeatVolumeSheet(ui: ui, seat: seat)
            }
        }
    }
}
