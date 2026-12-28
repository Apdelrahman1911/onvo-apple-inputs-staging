import SwiftUI

/// What players think: the average, how the votes are spread, and the member's own stars.
struct GameRatingsCard: View {
    let game: Game
    let model: GamePageModel
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("games.rating.title"))
            Card(padding: 20) {
                if game.ratingCount > 0 { summary } else { first }
                if !model.isCreator { input }
            }
        }
        .onvoAnimation(value: game.ratingCount > 0)
    }

    private var summary: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.lg))
            : AnyLayout(HStackLayout(alignment: .center, spacing: OnvoSpacing.xl))
        return layout {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: OnvoFormat.average(game.ratingAverage ?? 0))
                    .onvoFont(.number)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.text)
                    .contentTransition(.numericText(value: game.ratingAverage ?? 0))
                RatingStars(game.ratingAverage ?? 0, size: 15)
                Text(tr("games.rating.count", count: game.ratingCount))
                    .onvoFont(.meta)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.textSecondary)
                    .contentTransition(.numericText(value: Double(game.ratingCount)))
            }
            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("games.card.rating", ["average": OnvoFormat.average(game.ratingAverage ?? 0)])
                + ", " + tr("games.rating.count", count: game.ratingCount))
            if let votes = game.ratingDistribution { RatingBars(votes) }
        }
        .onvoAnimation(value: game.ratingAverage)
    }

    private var first: some View {
        HStack(spacing: OnvoSpacing.md) {
            Icon(.star, size: 24).foregroundStyle(OnvoColor.star)
            // The maker can not be the first.
            Text(tr(model.isCreator ? "ui.rating.none" : "games.rating.first")).onvoFont(.callout).foregroundStyle(OnvoColor.text)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var input: some View {
        Hairline().padding(.vertical, OnvoSpacing.xs)
        if app.isMember {
            stars
        } else {
            OnvoButton(tr("games.rating.signIn"), kind: .secondary, fullWidth: true) { router.asMember(.rate) {} }
        }
    }

    private var stars: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            HStack {
                Text(tr(model.vote == nil ? "games.rating.rate" : "games.rating.yours"))
                    .onvoFont(.label)
                    .foregroundStyle(OnvoColor.text)
                Spacer(minLength: OnvoSpacing.sm)
                if model.vote != nil {
                    Button { model.rate(nil) } label: {
                        Text(tr("games.rating.remove"))
                            .onvoLabelFont(.meta, weight: .semibold)
                            .foregroundStyle(OnvoColor.textSecondary)
                            .touchHeight(from: 22)
                    }
                    .buttonStyle(.pressable)
                    .transition(.opacity)
                }
            }
            // The place is kept until the server said what this member voted.
            RatingInput(model.vote, size: 30, onRate: model.rate)
                .padding(.horizontal, -7)
                .opacity(model.canRate ? 1 : 0)
                .disabled(!model.canRate)
                .accessibilityHidden(!model.canRate)
        }
        .onvoAnimation(OnvoMotion.control, value: model.vote)
    }
}
