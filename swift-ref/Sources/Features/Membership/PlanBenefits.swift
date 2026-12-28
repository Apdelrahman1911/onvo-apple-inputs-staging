import SwiftUI

/// What a plan opens. The second line says exactly what is meant.
enum PlanBenefit: CaseIterable, Identifiable {
    case badge, skins, themes, stories, rooms, senders, receipts, unsend, link, cards
    case publish, build, crew, remix, revenue, creatorBadge, everything

    var id: Self { self }

    /// - Parameter countsStories: false on servers that give everybody one story a day.
    static func of(_ tier: Membership, countsStories: Bool) -> [PlanBenefit] {
        tier == .creator ? [.publish, .crew, .build, .remix, .revenue, .creatorBadge, .everything]
            : [.rooms, .themes, .badge, .skins] + (countsStories ? [.stories] : []) + [.senders, .receipts, .unsend, .link, .cards]
    }

    init?(_ topic: MembershipFocus.Topic?) {
        switch topic {
        case .rooms, .voice: self = .rooms
        case .messages: self = .senders
        case .badge, .profile: self = .badge
        case .links: self = .link
        case .themes: self = .themes
        case .crew: self = .crew
        case .builder: self = .build
        case .remix: self = .remix
        case nil: return nil
        }
    }

    @MainActor var title: String {
        switch self {
        case .badge: tr("badge.plus")
        case .skins: tr("membership.plus.skins")
        case .themes: tr("membership.plus.themes")
        case .rooms: tr("membership.plus.rooms")
        case .stories: tr("membership.plus.stories")
        case .senders: tr("membership.plus.senders")
        case .receipts: tr("membership.plus.receipts")
        case .unsend: tr("membership.plus.unsend")
        case .link: tr("membership.plus.link")
        case .cards: tr("membership.plus.cards")
        case .publish: tr("membership.creator.publish")
        case .build: tr("membership.creator.build")
        case .crew: tr("membership.creator.crew")
        case .remix: tr("membership.creator.remix")
        case .revenue: tr("membership.creator.revenue")
        case .creatorBadge: tr("membership.creator.badge")
        case .everything: tr("membership.creator.everything")
        }
    }

    /// The first reason for the plan, and the money. They have the row to themselves.
    var isWide: Bool { [.rooms, .themes, .publish, .crew, .revenue].contains(self) }

    @MainActor var detail: String {
        switch self {
        case .badge: tr("membership.plus.badgeNote")
        case .skins: tr("membership.plus.skinsNote")
        case .themes: tr("membership.plus.themesNote")
        case .rooms: tr("membership.plus.roomsNote")
        case .stories: tr("membership.plus.storiesNote")
        case .senders: tr("membership.plus.sendersNote")
        case .receipts: tr("membership.plus.receiptsNote")
        case .unsend: tr("membership.plus.unsendNote")
        case .link: tr("membership.plus.linkNote")
        case .cards: tr("membership.plus.cardsNote")
        case .publish: tr("membership.creator.publishNote")
        case .build: tr("membership.creator.buildNote")
        case .crew: tr("membership.creator.crewNote")
        case .remix: tr("membership.creator.remixNote")
        case .revenue: tr("membership.creator.revenueNote")
        case .creatorBadge: tr("membership.creator.badgeNote")
        case .everything: tr("membership.creator.everythingNote")
        }
    }
}

/// The benefits as a board of small scenes. What the person was after stands on top.
struct PlanBenefitBoard: View {
    let tier: Membership
    var first: PlanBenefit?
    let isRaised: Bool
    @Environment(MembershipStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let gap: CGFloat = 10

    private var benefits: [PlanBenefit] {
        let all = PlanBenefit.of(tier, countsStories: store.status.value?.storyLimit != nil)
        guard let first, all.contains(first) else { return all }
        return [first] + all.filter { $0 != first }
    }

    /// Pairs of cards. One that has the row to itself is wide.
    private var rows: [[PlanBenefit]] {
        var rows: [[PlanBenefit]] = [], pair: [PlanBenefit] = []
        for benefit in benefits {
            if benefit.isWide || benefit == first || typeSize.isAccessibilitySize {
                rows.append([benefit])
            } else {
                pair.append(benefit)
                if pair.count == 2 {
                    rows.append(pair)
                    pair = []
                }
            }
        }
        return pair.isEmpty ? rows : rows + [pair]
    }

    var body: some View {
        VStack(spacing: Self.gap) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: Self.gap) {
                    ForEach(row) { benefit in
                        PlanBenefitCard(benefit: benefit, isWide: row.count == 1, isRaised: isRaised)
                    }
                }
                // Both cards of a row are as tall as the taller one.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct PlanBenefitCard: View {
    let benefit: PlanBenefit
    let isWide: Bool
    let isRaised: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isRow = isWide && !typeSize.isAccessibilitySize
        let layout = isRow ? AnyLayout(HStackLayout(spacing: OnvoSpacing.lg)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
        layout {
            if !isRow { PlanScene(benefit: benefit) }
            VStack(alignment: .leading, spacing: 3) {
                Text(benefit.title).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                Text(benefit.detail).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if isRow { PlanScene(benefit: benefit).frame(width: 140) }
        }
        .padding(OnvoSpacing.lg)
        // The words and pictures of one card never make the other one narrower.
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: isRow ? .center : .top)
        .cardSurface(isRaised: isRaised)
        .accessibilityElement(children: .combine)
    }
}
