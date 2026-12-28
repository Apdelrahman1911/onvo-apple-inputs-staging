import SwiftUI

/// How a crew looks to others: the leader with crest and square picture, and around them the people who wear the logo. Until
/// somebody is in it, our own example people show it.
struct CrewStage: View {
    let crew: Crew
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isUp = false

    private struct Wearer: Identifiable {
        let id: String
        let name: String
        let face: PlanFace
    }

    private var wearers: [Wearer] {
        guard crew.members.isEmpty else {
            return crew.members.prefix(4).map { Wearer(id: $0.id, name: $0.name, face: PlanFace(url: $0.avatarUrl, name: $0.name)) }
        }
        return [SamplePerson.maya, .leo, .kenji, .luna].map { Wearer(id: $0.rawValue, name: $0.name, face: PlanFace($0)) }
    }

    /// Around the picture in the middle, from its center.
    private static let places: [CGSize] = [
        CGSize(width: -78, height: -126), CGSize(width: 86, height: -96), CGSize(width: -84, height: 90), CGSize(width: 78, height: 128),
    ]

    var body: some View {
        if let user = app.status?.user {
            let name = user.displayName ?? user.username ?? ""
            let square = !crew.leads || crew.square, crown = !crew.leads || crew.crown
            let plain = user.avatarUrl.map { $0.hasSuffix("#business") ? String($0.dropLast(9)) : $0 }
            let logo = Affiliation(id: user.id, username: user.username ?? "", displayName: name, avatarUrl: plain.map { $0 + (square ? "#business" : "") })
            VStack(spacing: OnvoSpacing.lg) {
                ZStack {
                    Avatar(url: logo.avatarUrl, name: name, size: 94)
                        .background { AvatarShape(logo.avatarUrl).inset(by: -5).fill(OnvoColor.canvas) }
                        .shadow(color: .black.opacity(0.14), radius: 16, y: 8)
                        .offset(y: -22)
                    tag(MemberName(name, badges: [crew.verified ? BadgeMark(.business) : crown ? BadgeMark(.crew) : BadgeMark(.creator)], style: .callout, weight: .semibold))
                        .offset(y: 46)
                    ForEach(Array(wearers.enumerated()), id: \.element.id) { index, person in
                        tag(MemberName(person.name, badges: [BadgeMark(.plus), BadgeMark(artwork: .plus, meaning: .affiliate, business: logo)],
                                       style: .label, weight: .semibold), face: person.face)
                            .offset(y: isUp == index.isMultiple(of: 2) ? -3 : 3)
                            .animation(reduceMotion ? nil : .easeInOut(duration: 2.6 + Double(index) * 0.35).repeatForever(autoreverses: true), value: isUp)
                            .offset(Self.places[index])
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 326)
                .dynamicTypeSize(...DynamicTypeSize.large)
                .accessibilityHidden(true)
                .background { CrewGround() }
                .onvoCorners(30)
                Text(tr("crew.lead"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, OnvoSpacing.lg)
            }
            .frame(maxWidth: .infinity)
            .onvoAnimation(OnvoMotion.fade, value: crew)
            .onAppear { if !reduceMotion { isUp = true } }
        }
    }

    private func tag(_ name: some View, face: PlanFace? = nil) -> some View {
        HStack(spacing: 7) {
            face?.picture(28)
            name.foregroundStyle(OnvoColor.text).frame(maxWidth: 168).fixedSize()
        }
        .padding(.leading, face == nil ? 14 : 5)
        .padding(.trailing, 13)
        .frame(height: 38)
        .background(Color(light: 0xFFFFFF, dark: 0x232323), in: Capsule())
        .overlay { Capsule().strokeBorder(OnvoColor.artEdge, lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
    }
}

/// The sign of ONVO in fine gold lines on a warm, light ground, and on black in the dark. Gold is the color of the crest.
private struct CrewGround: View {
    private let gold = Color(light: 0xD48A00, dark: 0xFFC52E)

    var body: some View {
        LinearGradient(colors: [Color(light: 0xFFFBF0, dark: 0x141210), Color(light: 0xFAEFD3, dark: 0x0F0F0F)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            // Over the color, and not next to it: the sign is wider than the card.
            .overlay {
                OnvoSign()
                    .stroke(LinearGradient(colors: [gold.opacity(0.34), gold.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    .frame(width: 620, height: 320)
                    .rotationEffect(.degrees(-12))
                    .offset(x: 40, y: -10)
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
