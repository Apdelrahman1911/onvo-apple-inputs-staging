import SwiftUI
import UIKit
import OnvoPlay

/// Rooms anybody can find. A tap opens the invitation, it never enters at once.
struct PublicRooms: View {
    let entry: RoomEntryModel
    private static let refresh = Duration.seconds(8)
    @Environment(\.playerLinks) private var links

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("player.rooms.title")) {
                IconButton(.refresh, label: tr("player.rooms.refresh"), surface: .fill, size: 34) {
                    Task { await entry.refreshRooms() }
                }
            }
            list
            OnvoButton(tr("player.entry.pasteLink"), icon: .link, kind: .secondary, fullWidth: true, action: paste)
        }
        .onvoAnimation(value: entry.rooms)
        .task {
            while !Task.isCancelled {
                // The first answer also says that there is no connection.
                if NetworkStatus.shared.isOnline || entry.rooms == .loading { await entry.refreshRooms() }
                try? await Task.sleep(for: Self.refresh)
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        switch entry.rooms {
        case .loading:
            SkeletonList(3) { SkeletonRow(avatar: 0) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("player.rooms.loading"))
        case .failed:
            InfoNote(tr("player.rooms.failed"), icon: .alert, tone: .warning, actionTitle: tr("player.profile.retry")) {
                Task { await entry.refreshRooms() }
            }
        case .loaded(let rooms) where rooms.isEmpty:
            HStack(spacing: OnvoSpacing.md) {
                Icon(.globe, size: 22).accessibilityHidden(true)
                Text(tr("player.rooms.empty")).onvoFont(.callout)
            }
            .foregroundStyle(OnvoColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(OnvoSpacing.lg)
            .cardSurface(isRaised: true)
        case .loaded(let rooms):
            VStack(spacing: 0) {
                ForEach(rooms) { PublicRoomRow(room: $0, action: entry.open) }
            }
            .cardSurface(isRaised: true)
        }
    }

    private func paste() {
        // Reading the clipboard asks the person first, and only after this tap.
        switch entry.paste(UIPasteboard.general.string ?? "") {
        case .room: Haptics.play(.select)
        case .elsewhere(let link): links?.open(link)
        case .invalid: Haptics.play(.failure)
        }
    }
}

private struct PublicRoomRow: View {
    let room: RoomListing
    let action: (RoomListing) -> Void

    var body: some View {
        Button { action(room) } label: {
            HStack(spacing: OnvoSpacing.md) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: room.name)
                        .onvoFont(.callout, weight: .semibold)
                        .foregroundStyle(OnvoColor.text)
                        .lineLimit(1, large: 3)
                    Text(verbatim: limits).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: PlayerText.fraction(room.playing, room.capacity))
                    .onvoFont(.label)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.accent)
                    .accessibilityLabel(tr("player.a11y.people", ["count": room.playing]))
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .opacity(room.hasOpenSeat ? 1 : 0.5)
        }
        .buttonStyle(.row)
        .disabled(!room.hasOpenSeat)
    }

    private var limits: String {
        let limits = PlayerText.limits(room)
        return limits.isEmpty ? tr("player.facts.open") : limits
    }
}
