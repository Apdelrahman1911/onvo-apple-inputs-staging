import SwiftUI

/// The chips above the rooms. They stay below the bar while the list scrolls.
struct RoomFilterBar: View {
    @Bindable var model: RoomsModel
    @Binding var style: RoomCard.Style
    /// Rooms of one game have no art to choose.
    let offersStyles: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            ChipRow {
                Chip(tr("rooms.filter.openSeats"), isOn: model.filter.openSeats) {
                    Haptics.play(.select)
                    model.filter.openSeats.toggle()
                }
                if !app.isMember, model.offersGuestFilter {
                    Chip(tr("rooms.filter.guests"), isOn: model.filter.guests) {
                        Haptics.play(.select)
                        model.filter.guests.toggle()
                    }
                }
            }
            // Large text has one layout only, so there is nothing to choose.
            if offersStyles, !typeSize.isAccessibilitySize {
                IconButton(style == .grid ? .list : .grid, label: tr("rooms.view.label")) {
                    Haptics.play(.select)
                    withOnvoAnimation { style = style == .grid ? .row : .grid }
                }
                .accessibilityValue(tr(style == .grid ? "rooms.view.grid" : "rooms.view.list"))
                .padding(.trailing, OnvoSpacing.sm)
            }
        }
        .pinnedHeader()
    }
}
