import SwiftUI

/// Limits the rooms to some games. Nothing changes until Apply.
struct GameFilterSheet: View {
    let apply: ([Game]) -> Void
    @State private var chosen: [Game]
    @State private var search: OnlineGameSearch
    @Environment(\.dismiss) private var dismiss

    init(chosen: [Game], api: OnvoAPI, apply: @escaping ([Game]) -> Void) {
        self.apply = apply
        _chosen = State(initialValue: chosen)
        _search = State(initialValue: OnlineGameSearch(api: api))
    }

    private var isFull: Bool { chosen.count >= GameLimits.directoryGames }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("rooms.filter.game"), subtitle: status)
            SearchField(text: $search.text, prompt: tr("rooms.filter.searchGames"), isLoading: search.list.isRefreshing)
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.sm)
            ScrollView {
                OnlineGameList(search: search) { row($0) } footer: { EmptyView() }
            }
            .scrollDismissesKeyboard(.immediately)
            .bottomActionBar {
                if !chosen.isEmpty {
                    OnvoButton(tr("rooms.filter.clearAll"), kind: .secondary, size: .large) {
                        withOnvoAnimation(OnvoMotion.control) { chosen = [] }
                    }
                }
                OnvoButton(tr("rooms.filter.apply"), size: .large, fullWidth: true) {
                    apply(chosen)
                    dismiss()
                }
            }
        }
        .background(OnvoColor.sheet)
        .presentationDetents([.large])
    }

    private var status: String {
        if chosen.isEmpty { return tr("rooms.filter.allGames") }
        return isFull ? tr("rooms.filter.max", ["max": GameLimits.directoryGames]) : tr("rooms.filter.selected", ["count": chosen.count])
    }

    private func row(_ game: Game) -> some View {
        let isChosen = chosen.contains { $0.id == game.id }
        return Button {
            Haptics.play(.select)
            if isChosen { chosen.removeAll { $0.id == game.id } } else { chosen.append(game) }
        } label: {
            RoomGameRow(game: game) {
                Icon(isChosen ? .checkCircle : .plusCircle, filled: isChosen, size: 24)
                    .foregroundStyle(isChosen ? OnvoColor.accent : OnvoColor.textTertiary)
            }
        }
        .buttonStyle(.row)
        .disabled(isFull && !isChosen)
        .opacity(isFull && !isChosen ? 0.42 : 1)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

#if DEBUG
#Preview {
    GameFilterSheet(chosen: Array(RoomSamples.games.prefix(1)), api: OnvoAPI(client: .shared)) { _ in }
        .roomPreviewSetting()
}
#endif
