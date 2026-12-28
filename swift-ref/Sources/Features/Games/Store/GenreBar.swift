import SwiftUI

/// Genres in a row, with play mode and order behind the button at its end. It stays under the
/// bar while the games scroll, and says what is applied.
struct GenreBar: View {
    let model: GameListModel
    let margin: CGFloat
    var showsGenres = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsGenres {
                HStack(spacing: 0) {
                    ChipBar(selection: genre, choices: choices, label: tr("games.genre.label"))
                    GameFilterMenu(model: model).padding(.trailing, margin - 2)
                }
                // Lines the first chip up with the cards on wide pages.
                .padding(.leading, margin - OnvoSpacing.page)
            }
            if model.query.isFiltered { GameFilterSummary(model: model, margin: margin).transition(.opacity) }
        }
        .padding(.vertical, OnvoSpacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OnvoColor.canvas)
        .onvoAnimation(OnvoMotion.control, value: model.query.isFiltered)
    }

    private var choices: [Choice<GameCategory?>] {
        [Choice(nil, tr("games.genre.all"))] + GameCategory.allCases.map { Choice($0, tr($0.titleKey)) }
    }

    private var genre: Binding<GameCategory?> {
        Binding(get: { model.query.category }, set: { genre in Task { await model.change { $0.category = genre } } })
    }
}

/// Play mode and order that are on, and the way back.
struct GameFilterSummary: View {
    let model: GameListModel
    let margin: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.sm))
        return layout {
            Text(verbatim: GameFilterText.summary(model))
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            OnvoButton(tr("games.filters.clear"), kind: .plain, size: .small) { Task { await model.clearFilters() } }
        }
        .padding(.horizontal, margin)
    }
}

@MainActor
enum GameFilterText {
    /// "Multiplayer · Most played"
    static func summary(_ model: GameListModel) -> String {
        [model.query.mode == .all ? nil : mode(model.query.mode),
         model.query.sort == .standard ? nil : sort(model.query.sort, model.origin)].compactMap { $0 }.joined(separator: " · ")
    }

    static func mode(_ mode: GameQuery.Mode) -> String {
        switch mode {
        case .all: tr("games.filters.mode.all")
        case .online: tr("games.filters.multiplayer")
        case .solo: tr("games.filters.mode.solo")
        }
    }

    static func sort(_ sort: GameQuery.Sort, _ origin: GameListModel.Origin) -> String {
        switch sort {
        case .standard: tr(origin.standardSortKey)
        case .popular: tr("games.sort.popular")
        case .rating: tr("games.sort.rating")
        }
    }
}

/// Play mode and order in one system menu.
struct GameFilterMenu: View {
    enum Surface { case fill, toolbar }

    let model: GameListModel
    var surface = Surface.fill

    var body: some View {
        let isOn = model.query.isFiltered
        Menu {
            Picker(tr("games.filters.mode"), selection: mode) {
                ForEach(GameQuery.Mode.allCases, id: \.self) { Text(GameFilterText.mode($0)).tag($0) }
            }
            .pickerStyle(.inline)
            Picker(tr("games.filters.sort"), selection: sort) {
                ForEach(GameQuery.Sort.allCases, id: \.self) { Text(GameFilterText.sort($0, model.origin)).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            switch surface {
            case .fill:
                Icon(.sliders, size: 20)
                    .foregroundStyle(isOn ? OnvoColor.canvas : OnvoColor.text)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(width: 40, height: 40)
                    .background(isOn ? OnvoColor.text : OnvoColor.fill, in: Circle())
                    .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                    .contentShape(Rectangle())
            case .toolbar:
                Icon(.sliders, size: 22)
                    .foregroundStyle(OnvoColor.text)
                    .overlay(alignment: .topTrailing) {
                        if isOn { Circle().fill(OnvoColor.ring).frame(width: 8, height: 8).padding(.trailing, -3).padding(.top, -3) }
                    }
            }
        }
        .sensoryFeedback(.selection, trigger: model.query.mode)
        .sensoryFeedback(.selection, trigger: model.query.sort)
        .accessibilityLabel(tr("games.filters"))
        .accessibilityValue(isOn ? tr("games.filters.active") + ", " + GameFilterText.summary(model) : "")
    }

    private var mode: Binding<GameQuery.Mode> {
        Binding(get: { model.query.mode }, set: { mode in Task { await model.change { $0.mode = mode } } })
    }

    private var sort: Binding<GameQuery.Sort> {
        Binding(get: { model.query.sort }, set: { sort in Task { await model.change { $0.sort = sort } } })
    }
}
