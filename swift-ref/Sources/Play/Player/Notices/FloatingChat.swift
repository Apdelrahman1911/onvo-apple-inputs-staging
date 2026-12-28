import SwiftUI

/// The newest messages of the room on the left of the game, like the chat of a stream. A tap on one opens the chat where
/// it was written. Private messages never appear here, and the settings of the game turn all of it off.
struct FloatingChat: View {
    let ui: PlayerUI
    let geometry: PlayerGeometry
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var textSize
    private static let lifetime = Duration.seconds(6)

    private var chat: RoomChatModel { ui.session.chat }
    private var isShort: Bool { geometry.size.height < 510 }

    var body: some View {
        // With VoiceOver the same messages are announced instead.
        if !voiceOver {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(chat.floating) { entry in
                    Button { open(entry) } label: { line(entry) }
                        .buttonStyle(.pressable)
                        .task {
                            try? await Task.sleep(for: Self.lifetime)
                            if !Task.isCancelled { chat.dismissFloating(entry.id) }
                        }
                        .transition(.opacity.combined(with: .offset(y: 8)))
                }
            }
            .frame(width: width, alignment: .leading)
            .padding(.leading, max(geometry.gutter, geometry.safeArea.left, geometry.safeArea.right))
            .padding(.bottom, bottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .onvoAnimation(OnvoMotion.control, value: chat.floating.map(\.id))
            .onAppear { chat.clearFloating() }
            .accessibilityHidden(true)
        }
    }

    /// Above the joystick and buttons that games keep at the bottom.
    private var bottom: CGFloat {
        let height = geometry.size.height
        if isShort { return height * 0.42 }
        return geometry.size.width <= 680
            ? max(geometry.safeArea.bottom + 198, height * 0.28)
            : max(geometry.safeArea.bottom + 140, height * 0.23)
    }

    private var width: CGFloat {
        geometry.size.width <= 680 ? geometry.size.width * 0.74 : min(340, geometry.size.width * 0.65)
    }

    private func open(_ entry: RoomChatModel.Entry) {
        chat.target = entry.conversation
        ui.session.panel = .chat
    }

    private func line(_ entry: RoomChatModel.Entry) -> some View {
        let seat = entry.message.from
        return HStack(alignment: .top, spacing: 7) {
            SeatFace(seat: ui.room?.member(seat), person: ui.session.people[seat], name: entry.senderName, size: 20)
            words(entry).padding(.top, 1)
        }
        .padding(.leading, 7)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .background(Color(hex: 0x040805, alpha: 0.62), in: RoundedRectangle.onvo(OnvoRadius.lg))
        .contentShape(RoundedRectangle.onvo(OnvoRadius.lg))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func words(_ entry: RoomChatModel.Entry) -> some View {
        (Text(verbatim: "\u{2068}\(sender(entry))\u{2069} ").foregroundStyle(OnvoColor.lemon).onvoFace(.meta, weight: .bold, at: textSize)
            + Text(verbatim: entry.message.text).onvoFace(.meta, at: textSize))
            .foregroundStyle(.white)
            .lineLimit(isShort ? 1 : 2)
            .multilineTextAlignment(.leading)
    }

    private func sender(_ entry: RoomChatModel.Entry) -> String {
        guard entry.conversation == .group, let group = ui.room?.audience.group else { return entry.senderName }
        return PlayerText.line(group.label, entry.senderName)
    }
}
