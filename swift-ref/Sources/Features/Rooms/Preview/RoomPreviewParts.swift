import SwiftUI

/// The art of the game with the way out and the menu on top of it. It ends in its own blurred colors.
struct RoomPreviewHeader: View {
    let model: RoomPreviewModel
    @Binding var isReporting: Bool
    let close: () -> Void
    @Environment(AppModel.self) private var app
    static let height: CGFloat = 230
    /// How far the name reaches up into the art.
    static let overlap: CGFloat = 52

    var body: some View {
        RemoteImage(model.game?.cover) { CoverPlaceholder(title: model.game?.title ?? "", showsInitial: $0 == .missing) }
            .frame(height: Self.height)
            .overlay(alignment: .top) { OnvoGradient.artTop.frame(height: 90) }
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.45),
                                       .init(color: .black.opacity(0.35), location: 0.75), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .top) {
                GlassContainer {
                    HStack {
                        IconButton(.close, label: tr("common.close"), surface: .clearGlass, size: 40, action: close)
                        Spacer()
                        if let game = model.game { menu(game) }
                    }
                }
                .padding(OnvoSpacing.md)
            }
    }

    /// The sign-in takes the place of this sheet, so a guest comes back to it.
    private func report() {
        guard !app.isMember else { return isReporting = true }
        let target = model.target
        app.router.asMember(.general) { [router = app.router] in router.present(.roomPreview(target)) }
    }

    private func menu(_ game: Game) -> some View {
        Menu {
            Button { app.router.open(.game(GameTarget(game))) } label: { Label(tr("rooms.gameDetails"), onvo: .info) }
            Button { RoomWords.copyLink(game: game.id, room: model.target.id) } label: { Label(tr("share.copyLink"), onvo: .link) }
            if !game.isLink, model.room != nil {
                DangerButton(tr("games.report.room"), onvo: .flag, action: report)
            }
        } label: {
            Icon(.more, size: 21)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .glass(.clear, in: Circle(), interactive: true)
                .frame(minWidth: OnvoSize.touch, minHeight: OnvoSize.touch)
        }
        .accessibilityLabel(tr("rooms.setup.more"))
    }
}

/// The name of the room, who may enter and how full it is, centered on the colors of the art.
struct RoomPreviewTitle: View {
    let model: RoomPreviewModel
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 6) {
            if model.isChecking {
                skeleton
            } else {
                if let room = model.room {
                    Text(verbatim: RoomWords.name(room))
                        .onvoFont(.largeTitle)
                        .foregroundStyle(OnvoColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !model.isGone { seats(room) }
                }
                Text(access).onvoFont(.meta).foregroundStyle(OnvoColor.glowText)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var skeleton: some View {
        VStack(spacing: OnvoSpacing.md) {
            SkeletonLine(width: 210, height: 26)
            SkeletonLine(width: 150)
            SkeletonLine(width: 110, height: 10)
        }
        .skeleton()
        .accessibilityLabel(tr("rooms.preview.checking"))
    }

    private var access: String {
        let state = model.isGone ? "rooms.state.gone" : model.room.flatMap(RoomMark.init)?.titleKey ?? "rooms.state.open"
        if model.needsAccount { return tr("rooms.game.signIn") }
        var parts = [tr(state)]
        if let room = model.room, !model.isGone {
            if !app.isMember, model.game?.allowsGuests == true, room.allowGuests { parts.append(tr("rooms.state.guests")) }
            if room.requiresCode, state != "rooms.state.code" { parts.append(tr("rooms.state.code")) }
            if !room.listed { parts.append(tr("rooms.state.private")) }
        }
        return parts.joined(separator: " · ")
    }

    private func seats(_ room: Room) -> some View {
        Text([tr("rooms.seats", ["occupied": room.occupied, "capacity": room.capacity]),
              tr("rooms.playing", ["count": room.playing])].joined(separator: " · "))
            .onvoFont(.headline)
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(OnvoColor.text)
    }
}

/// What is known about the room and its game.
struct RoomPreviewFacts: View {
    let model: RoomPreviewModel
    let retry: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var network = NetworkStatus.shared

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            if model.isGone { InfoNote(tr("player.error.unavailable"), icon: .door) }
            if let note = staleNote {
                InfoNote(note, icon: network.isOnline ? .alert : .offline, tone: .warning, actionTitle: tr("rooms.retry"), action: retry)
            }
            if let room = model.room, !model.isGone {
                RoomPreviewPeople(room: room, people: model.people) { invite(to: room) }
                if !room.allowedCountries.isEmpty { countries(room) }
            }
            if let game = model.game { gameRow(game) }
        }
    }

    private func invite(to room: Room) {
        guard let game = model.game, !game.isLink else { return RoomWords.copyLink(game: model.target.game.id, room: room.id) }
        app.router.asMember(.general) { [router = app.router] in
            router.present(.shareGame(game, room: GameShareRoom(id: room.id, name: room.name)))
        }
    }

    private func countries(_ room: Room) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("rooms.setup.countries")).onvoFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.text)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(room.allowedCountries, id: \.self) { code in
                    if let country = PlayerText.country(code) {
                        HStack(spacing: 6) {
                            CountryFlag(country)
                            Text(PlayerText.countryName(country)).onvoLabelFont(.meta, weight: .regular)
                        }
                        .padding(.leading, 6)
                        .padding(.trailing, 11)
                        .frame(minHeight: 30)
                        .background(OnvoColor.fill, in: Capsule())
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("rooms.a11y.countries", ["countries": RoomWords.countries(room.allowedCountries)]))
    }

    private func gameRow(_ game: Game) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Button { app.router.open(.game(GameTarget(game))) } label: {
                HStack(spacing: OnvoSpacing.md) {
                    CoverImage(game.cover, title: game.title, ratio: .square, radius: OnvoRadius.md).frame(width: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(PlayerText.title(of: game)).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                        Text(verbatim: "\u{2066}@\(game.creator)\u{2069}").onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                    }
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityElement(children: .combine)
            .accessibilityHint(tr("rooms.gameDetails"))
            let text = game.manifest.text(in: L.shared.locale.rawValue).description
            if !text.isEmpty { ExpandableText(text: text, lines: 2, style: .callout) }
        }
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: true)
    }

    private var staleNote: String? {
        if !network.isOnline { return tr("player.error.offline_device") }
        switch model.problem {
        case .offline: return tr("player.error.offline_device")
        case .unreachable: return tr("player.error.service_unavailable")
        default: return nil
        }
    }
}

/// Open rooms of the same game, after this one ended.
struct RoomPreviewOthers: View {
    let items: [RoomItem]

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SectionHeader(tr("rooms.preview.others"))
                ForEach(items) { RoomCard(room: $0, style: .row) }
            }
        }
    }
}

/// The main button with inviting and copying next to it.
struct RoomPreviewBar: View {
    let model: RoomPreviewModel
    let action: RoomAction?
    let isBusy: Bool
    let isEnabled: Bool
    let refresh: () -> Void
    let press: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        layout {
            main.frame(maxWidth: .infinity)
            if !model.isGone, let game = model.game {
                HStack(spacing: OnvoSpacing.sm) {
                    if app.isMember, !game.isLink, let room = model.room {
                        IconButton(.personPlus, label: tr("invite.title.room"), surface: .fill, size: 52) {
                            app.router.present(.shareGame(game, room: GameShareRoom(id: room.id, name: room.name)))
                        }
                    }
                    IconButton(.link, label: tr("share.copyLink"), surface: .fill, size: 52) {
                        RoomWords.copyLink(game: game.id, room: model.target.id)
                    }
                }
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.md)
        .frame(maxWidth: .infinity)
        .background(OnvoColor.sheet.ignoresSafeArea(edges: .bottom))
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: OnvoSpacing.sm)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.sm))
    }

    @ViewBuilder
    private var main: some View {
        if let until = model.blockedUntil {
            waiting(tr("player.error.try_later"), until: until) { model.unblock() }
        } else if case .hostAway(let until) = action {
            // The room decides what comes after zero.
            waiting(tr("player.host.away"), until: until, over: refresh)
        } else if model.isGone, let game = model.game {
            OnvoButton(tr(app.isMember ? "rooms.create" : "rooms.signInToHost"), icon: .plus, size: .large, fullWidth: true) {
                let router = app.router
                router.asMember(.host) { router.present(.createRoom(GameTarget(game))) }
            }
        } else {
            OnvoButton(tr(action?.titleKey() ?? "rooms.join"), size: .large, fullWidth: true, isLoading: isBusy, action: press)
                .disabled(!isEnabled)
        }
    }

    private func waiting(_ text: String, until: Date, over: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Text(text).lineLimit(2).minimumScaleFactor(0.8)
            CountdownText(deadline: until)
        }
        .onvoFont(.callout, weight: .semibold)
        .foregroundStyle(OnvoColor.textSecondary)
        .padding(.horizontal, OnvoSpacing.lg)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(OnvoColor.fill, in: Capsule())
        .task(id: until) {
            try? await Task.sleep(for: .seconds(max(0, until.timeIntervalSinceNow)))
            if !Task.isCancelled { over() }
        }
    }
}
