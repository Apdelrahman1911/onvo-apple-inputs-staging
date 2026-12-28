import SwiftUI

/// What the badge next to a name stands for. The badge itself is the star: it hangs there like a charm, follows the finger
/// and catches the light. Below it is how it looks on the person and one sentence about it. It explains, and sells nothing.
/// A business shows who belongs to it, and a person which business that is; both can be opened. A Creator changes the own
/// badge right here.
struct BadgeSheet: View {
    let person: Author
    @State private var marks: [BadgeMark]
    @State private var shown: BadgeMark
    @State private var height: CGFloat = 420
    @State private var opened: Affiliation?
    /// The first ones who belong to this business, for the row that leads to all of them.
    @State private var people: [Author] = []
    @State private var showsPeople = false
    @State private var showsCrew = false
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    init(person: Author, marks: [BadgeMark], shown: BadgeMark) {
        self.person = person
        _marks = State(initialValue: marks)
        _shown = State(initialValue: shown)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.xl) {
                BadgeCharm(mark: shown).id(shown)
                VStack(spacing: OnvoSpacing.md) {
                    onPerson
                    VStack(spacing: 6) {
                        Text(shown.title).onvoFont(.title).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
                        Text(shown.meaningText).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                }
                if marks.count > 1 { others }
                if let business { affiliation(business) }
                if !people.isEmpty { affiliates }
                if canChange { CreatorBadgePicker(isRaised: true, showsPreview: false, onPick: change) }
                if leadsIt { OnvoButton(tr("crew.manage"), icon: .people, kind: .secondary, fullWidth: true) { showsCrew = true } }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.top, 44)
            .padding(.bottom, OnvoSpacing.lg)
            .readableWidth()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) { glow }
        .onvoAnimation(OnvoMotion.layout, value: shown)
        .onvoAnimation(OnvoMotion.layout, value: people.isEmpty)
        // The color belongs to the whole sheet. Behind the content alone, the glass of the system would show around it.
        .presentationBackground(OnvoColor.sheet)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(height)])
        .presentationDragIndicator(.visible)
        .task {
            guard marks.contains(where: { [.business, .crew].contains($0.meaning) }), people.isEmpty else { return }
            people = (try? await app.api.users.affiliates(of: person.username, limit: 6).items) ?? []
        }
        .sheet(isPresented: $showsCrew) { PageSheet { CrewView() }.presentationDragIndicator(.visible) }
        .sheet(isPresented: $showsPeople) {
            PageSheet { AffiliatesView(business: person) }.presentationDragIndicator(.visible)
        }
        .sheet(item: $opened) { business in
            PageSheet { ProfileView(target: ProfileTarget(handle: business.username, author: business.author)) }
                .presentationDragIndicator(.visible)
        }
    }

    private var glow: some View {
        RadialGradient(colors: [shown.tint.opacity(0.34), shown.tint.opacity(0)],
                       center: .top, startRadius: 0, endRadius: 300)
            .frame(height: 300)
            .offset(y: -20)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The same small badge that was tapped, where it was tapped.
    private var onPerson: some View {
        HStack(spacing: OnvoSpacing.sm) {
            Avatar(url: person.avatarUrl, name: person.name, size: 28)
            MemberName(person.name, badges: [shown], style: .label, weight: .semibold).foregroundStyle(OnvoColor.text)
        }
        .padding(.leading, 5)
        .padding(.trailing, 14)
        .padding(.vertical, 5)
        .background(OnvoColor.fill, in: Capsule())
        .accessibilityHidden(true)
    }

    private var others: some View {
        HStack(spacing: OnvoSpacing.sm) {
            ForEach(marks) { mark in
                Button { shown = mark } label: {
                    BadgeSeal(mark, size: 26)
                        .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                        .background(mark == shown ? OnvoColor.accentSoft : OnvoColor.fill, in: Circle())
                        .overlay { Circle().strokeBorder(mark == shown ? OnvoColor.ring : .clear, lineWidth: 1.5) }
                }
                .buttonStyle(.pressable)
                .accessibilityAddTraits(mark == shown ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: shown)
    }

    // MARK: The own badge

    /// A Creator chooses between five designs, right where the badge is.
    private var canChange: Bool { shown.meaning == .creator && app.isMember && app.status?.user.username == person.username }

    /// The own crew is looked after right here.
    private var leadsIt: Bool { shown.meaning == .crew && app.isMember && app.status?.user.username == person.username }

    private func change(_ art: BadgeArtwork) {
        let next = BadgeMark(artwork: art, meaning: .creator)
        marks = marks.map { $0 == shown ? next : $0 }
        shown = next
    }

    // MARK: The business

    /// The same row the other way round: a business and its people.
    private var affiliates: some View {
        Button { showsPeople = true } label: {
            HStack(spacing: OnvoSpacing.md) {
                Text(tr("badge.affiliates")).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                AvatarStack(Array(people.prefix(5)), max: 5, size: 34, border: OnvoColor.cardRaised)
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .frame(minHeight: OnvoSize.touch)
            .padding(OnvoSpacing.lg)
            .cardSurface(isRaised: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }

    private var business: Affiliation? { marks.compactMap(\.business).first }

    private func affiliation(_ business: Affiliation) -> some View {
        Button { opened = business } label: {
            HStack(spacing: OnvoSpacing.md) {
                BadgeSeal(BadgeMark(artwork: .plus, meaning: .affiliate, business: business), size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    // Below its own logo the sentence stands in the title already.
                    Text(verbatim: shown.business == nil ? tr("badge.affiliate", ["name": business.name]) : business.name)
                        .onvoFont(.callout, weight: .semibold)
                        .foregroundStyle(OnvoColor.text)
                    Text(verbatim: OnvoFormat.leftToRight("@" + business.username)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(OnvoSpacing.lg)
            .cardSurface(isRaised: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
    }
}

/// The badge as a thing: it pops in, sways a little, turns with the finger, and light runs over it now and then.
private struct BadgeCharm: View {
    let mark: BadgeMark
    @State private var isIn = false
    @State private var pull = CGSize.zero
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size: CGFloat = 116

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSince(start)
            let isHeld = pull != .zero
            BadgeSeal(mark, size: Self.size)
                .overlay { light(at: time).mask { BadgeSeal(mark, size: Self.size) } }
                .rotation3DEffect(.degrees(isHeld ? pull.width / 2.4 : sin(time * 1.3) * 16), axis: (0, 1, 0), perspective: 0.5)
                .rotation3DEffect(.degrees(isHeld ? -pull.height / 2.4 : cos(time * 0.9) * 7), axis: (1, 0, 0), perspective: 0.5)
                .shadow(color: mark.tint.opacity(0.45), radius: 26, y: 12)
        }
        .frame(width: Self.size, height: Self.size)
        .scaleEffect(isIn || reduceMotion ? 1 : 0.4)
        .rotationEffect(.degrees(isIn || reduceMotion ? 0 : -50))
        .contentShape(Rectangle().inset(by: -24))
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { pull = CGSize(width: $0.translation.width.clamped(to: 130), height: $0.translation.height.clamped(to: 130)) }
            .onEnded { _ in
                start = .now
                withOnvoAnimation(OnvoMotion.pop) { pull = .zero }
            })
        .sensoryFeedback(.impact(weight: .light), trigger: isIn)
        .onAppear { withOnvoAnimation(.spring(response: 0.5, dampingFraction: 0.58)) { isIn = true } }
        .accessibilityHidden(true)
    }

    /// A narrow band that crosses every few seconds.
    private func light(at time: TimeInterval) -> some View {
        let round = time.truncatingRemainder(dividingBy: 3.6) / 1.1
        return LinearGradient(colors: [.white.opacity(0), .white.opacity(0.65), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
            .frame(width: Self.size * 0.42, height: Self.size * 1.7)
            .rotationEffect(.degrees(24))
            .offset(x: (min(round, 1) * 2 - 1) * Self.size)
            .opacity(round < 1 && !reduceMotion ? 1 : 0)
            .blendMode(.plusLighter)
    }
}

private extension CGFloat {
    func clamped(to limit: CGFloat) -> CGFloat { Swift.min(Swift.max(self, -limit), limit) }
}

private extension BadgeMark {
    /// Says only what is true: a plan brings its badge, and nobody checked who the person is.
    /// The light around the badge. A logo has colors of its own.
    var tint: Color { business == nil ? artwork.sealColor : OnvoColor.text.opacity(0.5) }

    @MainActor var meaningText: String {
        switch meaning {
        case .plus: tr("badge.about.plus")
        case .creator: tr("badge.about.creator")
        case .business: tr("badge.about.business")
        case .crew: tr("badge.about.crew")
        case .affiliate: tr("badge.about.affiliate", ["name": business?.name ?? ""])
        case .verified: tr("badge.about.verified")
        case .arcade, .crown, .play: tr("badge.about.award")
        }
    }
}
