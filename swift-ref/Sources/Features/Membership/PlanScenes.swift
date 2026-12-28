import SwiftUI

/// What a benefit looks like in the app, small and without words. The words stand next to it.
struct PlanScene: View {
    let benefit: PlanBenefit
    @Environment(AppModel.self) private var app

    static let height: CGFloat = 84

    var body: some View {
        scene
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .dynamicTypeSize(.large)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var scene: some View {
        switch benefit {
        case .badge: badge
        case .skins: skins
        case .themes: themes
        case .stories: stories
        case .senders: senders
        case .receipts: receipts
        case .unsend: unsend
        case .link: link
        case .cards: StyleCards()
        case .creatorBadge: creatorBadges
        case .build: build
        case .crew: crew
        case .remix: remix
        case .revenue: revenue
        case .rooms: VoiceWave(color: OnvoColor.ring).frame(height: 54)
        case .publish: StoreShelf()
        case .everything: BadgeSeal(.plus, size: 60)
        }
    }

    private var user: Status.User? { app.isMember ? app.status?.user : nil }
    private var name: String { user.flatMap { $0.displayName ?? $0.username } ?? "ONVO" }

    @ViewBuilder
    private func face(_ size: CGFloat) -> some View {
        if let user { Avatar(url: user.avatarUrl, name: name, size: size) } else { GuestAvatar(size: size) }
    }

    private var badge: some View {
        HStack(spacing: 6) {
            Text(verbatim: name).onvoFont(.title2).foregroundStyle(OnvoColor.text).lineLimit(1).minimumScaleFactor(0.7)
            BadgeSeal(.plus, size: 26)
        }
    }

    /// A square picture with the crest, and the people around it.
    private var crew: some View {
        HStack(spacing: -10) {
            Group {
                if let user { Avatar(url: user.avatarUrl.map { AvatarShape($0).isSquare ? $0 : $0 + "#business" }, name: name, size: 64) } else { GuestAvatar(size: 64) }
            }
            .overlay(alignment: .bottomTrailing) { BadgeSeal(.crew, size: 26).offset(x: 7, y: 6) }
            .zIndex(1)
            ForEach([SamplePerson.maya, .leo], id: \.self) { person in
                SampleFace(person, size: 46).padding(3).background(OnvoColor.cardRaised, in: Circle())
            }
            .padding(.leading, 6)
        }
    }

    /// The same words in three different chats.
    private var themes: some View {
        ZStack {
            chat(.cherry).rotationEffect(.degrees(-9)).offset(x: -36, y: 3)
            chat(.frost).rotationEffect(.degrees(9)).offset(x: 36, y: 3)
            chat(.midnight).shadow(color: .black.opacity(0.3), radius: 8, y: 3)
        }
    }

    private func chat(_ theme: ChatSkin) -> some View {
        ThemeSwatch(look: ChatLook(theme)).frame(width: 58, height: 80).onvoCorners(OnvoRadius.md)
    }

    /// The same person on three different pages, each a world of its own.
    private var skins: some View {
        ZStack {
            page(.white, .leading, .ember).rotationEffect(.degrees(-9)).offset(x: -40, y: 4)
            page(Color(hex: 0xFFE3EE), .trailing, .candy).rotationEffect(.degrees(9)).offset(x: 40, y: 4)
            page(Color(hex: 0x120A33), .center, .royal).shadow(color: .black.opacity(0.4), radius: 8, y: 3)
        }
    }

    private func page(_ color: Color, _ side: HorizontalAlignment, _ art: PlanArt) -> some View {
        let ink = art == .royal ? Color.white : .black
        return VStack(alignment: side, spacing: 4) {
            PlanCover(art).frame(height: 36)
            VStack(alignment: side, spacing: 4) {
                face(22).padding(.top, -15)
                Capsule().fill(ink.opacity(0.8)).frame(width: 24, height: 4)
                Capsule().fill(ink.opacity(0.3)).frame(width: 34, height: 4)
            }
            .padding(.horizontal, 6)
            Spacer(minLength: 0)
        }
        .frame(width: 56, height: 78)
        .background(color)
        .onvoCorners(OnvoRadius.md)
    }

    /// Words go in, a game comes out.
    private var build: some View {
        ZStack {
            cover(.theDeep).offset(x: 34)
            bubble.scaleEffect(0.86).offset(x: -24, y: 14).shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        }
    }

    private var remix: some View {
        ZStack {
            // The same game twice, the second time in somebody's own colors.
            cover(.forest).rotationEffect(.degrees(-7)).offset(x: -34)
            cover(.forest).hueRotation(.degrees(190)).rotationEffect(.degrees(7)).offset(x: 34)
            mark(.refresh)
        }
    }

    private func cover(_ art: PlanArt) -> some View {
        PlanCover(art).frame(width: 64, height: 82).onvoCorners(OnvoRadius.lg)
    }

    private var revenue: some View {
        let parts: [CGFloat] = [0.24, 0.38, 0.32, 0.56, 0.7, 1]
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(parts.indices, id: \.self) { index in
                RoundedRectangle.onvo(6)
                    .fill(index == parts.count - 1 ? OnvoColor.lemon : OnvoColor.fillPressed)
                    .frame(width: 15, height: Self.height * parts[index])
            }
        }
    }

    private func mark(_ icon: OnvoIcon) -> some View {
        Icon(icon, size: 24).foregroundStyle(OnvoColor.canvas).frame(width: 46, height: 46).background(OnvoColor.text, in: Circle())
    }

    /// One arc for every story of a full ring.
    private var stories: some View {
        let count = 20, gap = 0.012
        return face(58)
            .overlay {
                ZStack {
                    ForEach(0..<count, id: \.self) { index in
                        Circle()
                            .trim(from: Double(index) / Double(count) + gap / 2, to: Double(index + 1) / Double(count) - gap / 2)
                            .stroke(OnvoColor.ring, style: StrokeStyle(lineWidth: 3.5, lineCap: .butt))
                    }
                }
                .rotationEffect(.degrees(-90))
                .padding(-8)
            }
    }

    private var senders: some View {
        HStack(spacing: -10) {
            hint(.globe)
            GuestAvatar(size: 62).padding(3).background(OnvoColor.cardRaised, in: Circle()).zIndex(1)
            hint(.phoneDevice)
        }
    }

    private func hint(_ icon: OnvoIcon) -> some View {
        Icon(icon, size: 22).foregroundStyle(OnvoColor.text).frame(width: 46, height: 46).background(OnvoColor.fill, in: Circle())
    }

    private var receipts: some View {
        HStack(alignment: .bottom, spacing: 6) {
            bubble
            Icon(.checkDouble, size: 24).foregroundStyle(BadgeArtwork.plus.sealColor)
        }
    }

    private var unsend: some View {
        bubble
            .opacity(0.4)
            .overlay { mark(.undo) }
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 7) {
            Capsule().frame(width: 62, height: 6)
            Capsule().frame(width: 40, height: 6)
        }
        .foregroundStyle(OnvoColor.onAction.opacity(0.7))
        .padding(.horizontal, 14)
        .frame(height: 50)
        .background(OnvoColor.lemon, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6,
                                                                topTrailingRadius: 20, style: .continuous))
    }

    private var link: some View {
        // As it stands in a chat: the picture for itself, and below it who it is and the address.
        VStack(alignment: .leading, spacing: 0) {
            PlanCover(.road).frame(height: 44)
            HStack(spacing: 7) {
                face(26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name).onvoFont(.caption, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(verbatim: "onvo.me").onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 40)
        }
        .frame(width: 138)
        .background(OnvoColor.fill)
        .onvoCorners(OnvoRadius.xl)
    }

    private var creatorBadges: some View {
        HStack(spacing: 8) {
            BadgeSeal(.arcade, size: 38).rotationEffect(.degrees(-10))
            BadgeSeal(.creator, size: 58)
            BadgeSeal(.crown, size: 38).rotationEffect(.degrees(10))
        }
    }
}

/// Three of the styles that come with Plus, drawn for whoever looks.
private struct StyleCards: View {
    @Environment(AppModel.self) private var app
    @State private var card: ShareCardModel?
    private static let designs: [ShareDesign] = [.holo, .duotone, .magazine]

    var body: some View {
        ZStack {
            style(0).rotationEffect(.degrees(-12)).offset(x: -36, y: 4)
            style(2).rotationEffect(.degrees(12)).offset(x: 36, y: 4)
            style(1).shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        }
        .task {
            guard card == nil else { return }
            let me = app.isMember ? app.status?.user : nil
            let person = me.map { Author(id: $0.id, username: $0.username ?? "", displayName: $0.displayName, avatarUrl: $0.avatarUrl) } ?? .guest
            let next = ShareCardModel(item: .profile(person))
            await next.load(app.status)
            for design in Self.designs {
                next.drawSmall(design, on: .portrait)
                await Task.yield()
            }
            card = next
        }
    }

    @ViewBuilder
    private func style(_ index: Int) -> some View {
        Group {
            if let picture = card?.small[.portrait]?[Self.designs[index]] {
                Image(uiImage: picture).resizable().interpolation(.high).scaledToFit()
            } else {
                OnvoColor.fillPressed
            }
        }
        .frame(width: 62, height: 78)
        .onvoCorners(OnvoRadius.md)
    }
}

/// Games side by side as in the Store.
private struct StoreShelf: View {
    var body: some View {
        ZStack {
            cover(.climb, 50).offset(x: -42)
            cover(.neonStreet, 50).offset(x: 42)
            cover(.neonShop, 66)
        }
    }

    private func cover(_ art: PlanArt, _ width: CGFloat) -> some View {
        PlanCover(art).frame(width: width, height: width * 1.24).onvoCorners(width * 0.22).shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }
}

/// People in a room who talk one after the other, with the ring they have in a real one. The
/// person who looks at it is in the middle.
struct VoiceCrowd: View {
    var url: String?
    var name: String?
    var size: CGFloat = 76

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let step = 1.4
    /// Who talks at each step. Two at once is what a room sounds like.
    private static let turns: [Set<Int>] = [[2], [2, 3], [1], [2], [0], [4, 2]]
    /// Smaller to both sides.
    private static let scales: [CGFloat] = [0.56, 0.74, 1, 0.74, 0.56]

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.step)) { context in
            let turn = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate / Self.step)
            let talking = Self.turns[turn % Self.turns.count]
            HStack(spacing: size * 0.18) {
                ForEach(Self.scales.indices, id: \.self) { index in
                    let isTalking = talking.contains(index)
                    face(index)
                        .overlay {
                            Circle().strokeBorder(OnvoColor.lemon, lineWidth: 3).padding(-6).opacity(isTalking ? 1 : 0)
                        }
                        .scaleEffect(isTalking && !reduceMotion ? 1.05 : 1)
                }
            }
            .animation(.easeOut(duration: 0.25), value: talking)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func face(_ index: Int) -> some View {
        let size = size * Self.scales[index]
        if index == 2, let name { Avatar(url: url, name: name, size: size) } else { SampleFace([.sana, .maya, .ava, .leo, .tariq][index], size: size) }
    }
}
