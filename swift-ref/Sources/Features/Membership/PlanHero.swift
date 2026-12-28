import SwiftUI

/// The top of the plans: the name of the plan in large words, and below it one card that shows what it is for. Plus is a game
/// with friends who talk in it, Creator a sentence and the game it became.
struct PlanHero: View {
    let art: BadgeArtwork
    let title: String
    let text: String
    /// A quiet line below the text, such as who bills the plan.
    var note: String?
    /// The height of the bar above.
    let topInset: CGFloat
    /// False until a new plan has landed on the face.
    var isSealed = true
    /// Somebody who gets the plan as a gift. Otherwise it is about whoever looks.
    var person: Author?
    /// The color of the page.
    var surface = OnvoColor.sheet

    @Environment(AppModel.self) private var app

    private var face: PlanFace {
        if let person { return PlanFace(url: person.avatarUrl, name: person.name) }
        let user = app.isMember ? app.status?.user : nil
        return PlanFace(url: user?.avatarUrl, name: user?.displayName ?? user?.username ?? "")
    }

    private var isCreator: Bool { ![.plus, .onvo, .business].contains(art) }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 10) {
                    Text(title).font(OnvoFont.font(.semibold, size: 38)).tracking(-1.4).lineLimit(2).minimumScaleFactor(0.7)
                    BadgeSeal(art, size: 32).scaleEffect(isSealed ? 1 : 0.2).opacity(isSealed ? 1 : 0)
                }
                Text(text).onvoFont(.body).foregroundStyle(OnvoColor.textSecondary)
                if let note { Text(note).onvoFont(.meta).foregroundStyle(OnvoColor.textTertiary) }
            }
            .foregroundStyle(OnvoColor.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if isCreator { IdeaStage() } else { RoomStage(me: face) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .readableWidth(560)
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, topInset + 6)
        .padding(.bottom, OnvoSpacing.xl)
        .background(surface)
        .onvoAnimation(OnvoMotion.pop, value: isSealed)
    }
}

struct PlanFace: Hashable {
    let url: String?
    let name: String
    /// One of our own example people, whose picture is part of the app.
    var sample: SamplePerson?

    init(url: String?, name: String) { (self.url, self.name) = (url, name) }
    @MainActor init(_ sample: SamplePerson) { (url, name, self.sample) = (nil, sample.name, sample) }

    @MainActor @ViewBuilder
    func picture(_ size: CGFloat) -> some View {
        if let sample { SampleFace(sample, size: size) } else { Avatar(url: url, name: name, size: size) }
    }
}

/// A scene in a card, with a slow movement in it. What stands on it is glass.
private struct PlanStage<Content: View>: View {
    let scene: String
    @ViewBuilder let content: () -> Content
    @State private var isFar = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 206, maxHeight: 206)
            .background {
                Color.clear
                    .overlay { Image(scene).resizable().scaledToFill().scaleEffect(isFar ? 1.14 : 1.02).offset(x: isFar ? -10 : 8) }
                    .overlay { LinearGradient(colors: [.black.opacity(0.16), .clear, .black.opacity(0.34)], startPoint: .top, endPoint: .bottom) }
            }
            .onvoCorners(30)
            .artEdge(30)
            // Glass on a picture has the colors for dark in both themes.
            .environment(\.colorScheme, .dark)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { isFar = true }
            }
    }
}

/// Plus: a game runs, and friends talk in it.
private struct RoomStage: View {
    let me: PlanFace
    @State private var friends: [PlanFace] = []
    @Environment(AppModel.self) private var app

    var body: some View {
        PlanStage(scene: "Plans/Plus") {
            VStack(alignment: .leading) {
                HStack(spacing: 6) {
                    Circle().fill(OnvoColor.lemon).frame(width: 7, height: 7)
                    Text(tr("games.card.playing", ["count": friends.count + 1])).onvoLabelFont(.meta, weight: .semibold)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .glass(.regular, in: Capsule())
                Spacer()
                HStack(spacing: 12) {
                    TimelineView(.periodic(from: .now, by: 1.6)) { context in
                        let faces = [me] + friends, talking = Int(context.date.timeIntervalSinceReferenceDate / 1.6) % faces.count
                        HStack(spacing: 9) {
                            ForEach(Array(faces.enumerated()), id: \.offset) { index, face in
                                face.picture(38)
                                    .overlay { Circle().strokeBorder(OnvoColor.lemon, lineWidth: 2.5).padding(-4).opacity(index == talking ? 1 : 0) }
                            }
                        }
                        .animation(.easeOut(duration: 0.25), value: talking)
                    }
                    VoiceWave().frame(maxWidth: .infinity).frame(height: 26)
                    Icon(.mic, filled: true, size: 20).foregroundStyle(OnvoColor.onAction)
                        .frame(width: 40, height: 40).background(OnvoColor.lemon, in: Circle())
                }
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .frame(height: 60)
                .glass(.regular, in: Capsule())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task {
            guard friends.isEmpty else { return }
            // People this member follows. Nobody finds strangers here: our own example people take the free places.
            var faces: [PlanFace] = []
            if let id = app.isMember ? app.status?.user.id : nil {
                let found = (try? await app.api.users.following(userId: id, limit: 10).items) ?? []
                faces = found.filter { $0.id != id && $0.avatarUrl != me.url && AvatarFace(address: $0.avatarUrl, name: $0.name).isPicture }
                    .prefix(3).map { PlanFace(url: $0.avatarUrl, name: $0.name) }
            }
            friends = faces + [SamplePerson.leo, .maya, .sana].prefix(3 - faces.count).map { PlanFace($0) }
        }
        .onvoAnimation(OnvoMotion.layout, value: friends)
    }
}

/// Creator: the sentence, and the game it became.
private struct IdeaStage: View {
    var body: some View {
        let idea = IdeaPreset.wave
        PlanStage(scene: "Plans/Creator") {
            VStack(spacing: 0) {
                Text(verbatim: Self.first(tr(idea.textKey)))
                    .onvoFont(.callout, weight: .medium)
                    .foregroundStyle(OnvoColor.onAction)
                    .lineLimit(2)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(OnvoColor.lemon, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous))
                    .frame(maxWidth: 250, alignment: .trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Spacer()
                HStack(spacing: 12) {
                    Text(tr(idea.titleKey)).onvoFont(.headline).foregroundStyle(.white).lineLimit(1)
                    Spacer()
                    Icon(.play, filled: true, size: 18).foregroundStyle(.black).frame(width: 40, height: 40).background(.white, in: Circle())
                }
                .padding(.leading, 20)
                .padding(.trailing, 10)
                .frame(height: 60)
                .glass(.regular, in: Capsule())
            }
        }
    }

    /// The first sentence says enough.
    private static func first(_ text: String) -> String {
        guard let end = text.firstIndex(where: { ".。।۔".contains($0) }) else { return text }
        return String(text[...end])
    }
}

/// The sound of people who talk, as moving bars.
struct VoiceWave: View {
    var color = OnvoColor.lemon
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let step: CGFloat = 6, count = Int(size.width / step)
                for index in 0..<max(count, 0) {
                    let place = Double(index), edge = sin(.pi * (place + 0.5) / Double(max(count, 1)))
                    let level = abs(sin(time * 3.1 + place * 0.55) * 0.55 + sin(time * 5.3 + place * 1.7) * 0.45) * edge
                    let height = max(3, size.height * level)
                    context.fill(Path(roundedRect: CGRect(x: CGFloat(index) * step + 1.5, y: (size.height - height) / 2, width: 3, height: height), cornerRadius: 1.5), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A face with a seal on its edge. The gap is cut out, so it can stand on art.
struct SealedFace: View {
    let url: String?
    let name: String
    let art: BadgeArtwork
    let size: CGFloat
    var isSealed = true

    private var seal: CGFloat { (size * 0.38).rounded() }

    var body: some View {
        Avatar(url: url, name: name, size: size)
            .overlay(alignment: .bottomTrailing) {
                ZStack {
                    BadgeShapeCut(art: art, size: seal + size * 0.09)
                    BadgeSeal(art, size: seal)
                }
                .frame(width: seal, height: seal)
                .offset(x: size * 0.04, y: size * 0.03)
                .scaleEffect(isSealed ? 1 : 0.2, anchor: .center)
                .opacity(isSealed ? 1 : 0)
                .id(art)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            .compositingGroup()
            .onvoAnimation(OnvoMotion.pop, value: art)
            .accessibilityHidden(true)
    }
}

/// The outline of a seal, taken away from what lies below it.
private struct BadgeShapeCut: View {
    let art: BadgeArtwork
    let size: CGFloat

    var body: some View { BadgeSeal(art, size: size).blendMode(.destinationOut) }
}
