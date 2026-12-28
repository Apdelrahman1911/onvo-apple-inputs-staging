import SwiftUI

/// The people of a crew as a team: a card for each, with the logo they wear. A tap shows what can be done.
struct CrewRoster: View {
    let crew: Crew
    /// The logo on their pictures.
    let logo: String?
    let canGift: Bool
    let onInvite: () -> Void
    let onGift: (Author) -> Void
    let onRemove: (Author) -> Void
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 220 : 104), spacing: 10)], spacing: 10) {
            ForEach(crew.members) { person in card(person, isInside: true) }
            ForEach(crew.invites) { person in card(person, isInside: false) }
            if crew.members.isEmpty, crew.invites.isEmpty { ForEach(0..<3, id: \.self) { _ in seat } }
        }
    }

    private func needsPlus(_ person: Author) -> Bool { !person.hasPlan && !crew.verified }

    private func card(_ person: Author, isInside: Bool) -> some View {
        let wearsLogo = isInside && !needsPlus(person)
        return Menu {
            // Whoever is in it has Plus. Only somebody who still waits, or whose plan ran out, can be given one.
            if needsPlus(person) {
                Section(tr("crew.plus.title", ["name": person.name])) {
                    if canGift { Button { onGift(person) } label: { Label(tr("crew.gift"), onvo: .gift) } }
                }
            }
            Button { router.open(Route.profile(person)) } label: { Label(tr("shell.viewProfile"), onvo: .person) }
            Divider()
            DangerButton(tr(isInside ? "crew.remove" : "crew.takeBack"), onvo: isInside ? .personRemove : .close) { onRemove(person) }
        } label: {
            VStack(spacing: OnvoSpacing.sm) {
                Avatar(url: person.avatarUrl, name: person.name, size: 62)
                    .opacity(wearsLogo ? 1 : 0.55)
                    .overlay(alignment: .bottomTrailing) {
                        if wearsLogo, let logo {
                            Avatar(url: logo, name: "", size: 24)
                                .background { AvatarShape(logo).inset(by: -2.5).fill(OnvoColor.card) }
                                .offset(x: 5, y: 4)
                        }
                    }
                VStack(spacing: 1) {
                    Text(verbatim: person.name).onvoLabelFont(.label, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(verbatim: state(person, isInside: isInside))
                        .onvoLabelFont(.caption, weight: needsPlus(person) ? .semibold : .regular)
                        .foregroundStyle(needsPlus(person) ? OnvoColor.accent : OnvoColor.textSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .cardSurface(radius: OnvoRadius.xxl)
            .contentShape(RoundedRectangle.onvo(OnvoRadius.xxl))
        }
        .accessibilityElement(children: .combine)
    }

    private func state(_ person: Author, isInside: Bool) -> String {
        if needsPlus(person) { return tr("crew.waitsForPlus") }
        return isInside ? OnvoFormat.leftToRight("@\(person.username)") : tr("crew.invited")
    }

    /// A free place. Three of them say more than an empty page.
    private var seat: some View {
        Button(action: onInvite) {
            VStack(spacing: OnvoSpacing.sm) {
                Icon(.plus, size: 22)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .frame(width: 62, height: 62)
                    .background { Circle().strokeBorder(OnvoColor.textTertiary, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) }
                Text(tr("crew.ask")).onvoLabelFont(.label).foregroundStyle(OnvoColor.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .cardSurface(radius: OnvoRadius.xxl)
            .contentShape(RoundedRectangle.onvo(OnvoRadius.xxl))
        }
        .buttonStyle(.pressable)
    }
}
