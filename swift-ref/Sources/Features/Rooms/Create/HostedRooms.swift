import SwiftUI

/// The limit of the plan is reached. Ending one of these makes room, and the new one opens by itself.
struct HostedRooms: View {
    let model: CreateRoomModel
    let open: (OpenedRoom) -> Void
    let freed: () -> Void
    @State private var asksToEnd: OpenedRoom?
    @Environment(PlayCenter.self) private var play

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            InfoNote(tr("player.error.room_limit"), icon: .door, tone: .warning)
            if model.isLoadingHosted {
                SkeletonList(2) { SkeletonRow(avatar: 0) }.padding(.horizontal, -OnvoSpacing.page)
            } else {
                if !model.hosted.isEmpty {
                    SectionHeader(tr("rooms.hosting.title"))
                    ForEach(model.hosted) { row($0) }
                }
                Hint(tr("rooms.hosting.elsewhere"))
            }
            if model.endFailed { Hint(tr("player.error.unknown"), icon: .alert, tone: .danger) }
        }
        .confirmationDialog(tr("player.room.endAsk"), isPresented: Binding(get: { asksToEnd != nil }, set: { if !$0 { asksToEnd = nil } }),
                            titleVisibility: .visible, presenting: asksToEnd) { room in
            Button(tr("player.room.end"), role: .destructive) { end(room) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("player.room.endBody"))
        }
    }

    private func row(_ room: OpenedRoom) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Text(verbatim: "\u{2068}\(room.name)\u{2069}").onvoFont(.headline).foregroundStyle(OnvoColor.text).lineLimit(2)
            FlowLayout(spacing: OnvoSpacing.sm, lineSpacing: OnvoSpacing.sm) {
                OnvoButton(tr("rooms.back"), kind: .secondary, size: .small) { open(room) }
                OnvoButton(tr("player.room.end"), kind: .destructive, size: .small, isLoading: model.ending.contains(room.id)) {
                    asksToEnd = room
                }
                .disabled(!model.ending.isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: true)
    }

    private func end(_ room: OpenedRoom) {
        Haptics.play(.warning)
        Task { if await model.end(room, play) { freed() } }
    }
}
