import SwiftUI

/// The sheets that belong to one profile.
enum ProfileSheet: Identifiable {
    case ask(Author)
    /// After the first message of a guest.
    case join(Author)
    case share(ShareItem)
    case suggested(SuggestedPeople)
    case edit

    var id: String {
        switch self {
        case .ask: "ask"
        case .join: "join"
        case .share: "share"
        case .suggested: "suggested"
        case .edit: "edit"
        }
    }
}

struct ProfileSheetContent: View {
    let sheet: ProfileSheet
    let ask: AskModel
    /// Puts another sheet in the place of this one.
    let show: (ProfileSheet) -> Void

    var body: some View {
        switch sheet {
        case .ask(let person): AskEditor(person: person, model: ask) { show(.join(person)) }
        case .join(let person): AskJoinSheet(name: person.name)
        case .share(let item): ShareSheet(item: item)
        case .suggested(let suggested): SuggestedPeopleSheet(suggested: suggested)
        case .edit: NavigationStack { ProfileEditor() }
        }
    }
}

/// The ways out of the own profile, and the room of somebody else.
struct ProfileToolbar: ToolbarContent {
    let isOwn: Bool
    let isRoot: Bool
    /// Whose room is offered here once its card is out of sight.
    let playing: String?

    @Environment(AppRouter.self) private var router

    var body: some ToolbarContent {
        if let playing {
            ToolbarItem(placement: .topBarTrailing) { PresencePill(handle: playing) }
        }
        if isOwn {
            // A pushed page has its way back there.
            ToolbarItem(placement: isRoot ? .topBarLeading : .topBarTrailing) {
                BarButton(.qrCode, label: tr("mylink.title")) { router.present(.myLink) }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                // The number on the tab leads here, so the way to what it counts is here too.
                NotificationsBell { BarBell(badge: $0) }
                BarButton(.settings, label: tr("settings.title")) { router.open(Route.settings(nil)) }
            }
        }
    }
}

/// What a menu in the toolbar shows, drawn like `BarButton`.
struct BarFace: View {
    let icon: OnvoIcon

    init(_ icon: OnvoIcon) { self.icon = icon }

    var body: some View {
        let mark = Icon(icon, size: 20).foregroundStyle(OnvoColor.text)
        if #available(iOS 26.0, *) { mark } else { mark.glassCircle(diameter: 36) }
    }
}

/// The bell with its count, drawn like `BarButton`.
private struct BarBell: View {
    let badge: Int

    var body: some View {
        if #available(iOS 26.0, *) {
            bell
        } else {
            bell.glassCircle(diameter: 36)
        }
    }

    private var bell: some View {
        Icon(.bell, size: 20)
            .foregroundStyle(OnvoColor.text)
            .overlay(alignment: .topTrailing) { CountBadge(badge).padding(.trailing, -9).padding(.top, -9) }
    }
}

/// A toolbar button that stays readable over art. iOS 26 puts its own glass behind it.
private struct BarButton: View {
    let icon: OnvoIcon
    let label: String
    let action: () -> Void

    init(_ icon: OnvoIcon, label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            IconButton(icon, label: label, action: action)
        } else {
            IconButton(icon, label: label, surface: .glass, size: 36, action: action)
        }
    }
}

/// People who wait for an answer, with the same card as in the notifications. Only while there are any. It can be closed here,
/// stays in the notifications, and is back as soon as somebody new asks.
struct OwnFollowRequests: View {
    @Environment(AppModel.self) private var app
    @Environment(LiveUpdates.self) private var live
    @State private var requests: FollowRequestsModel?
    /// Who was in it when it was closed, by account.
    @AppStorage("followRequests.closed") private var closed = ""

    private var mark: String { "\(app.status?.user.id ?? ""):" }

    private func isOpen(_ people: [Author]) -> Bool {
        guard closed.hasPrefix(mark) else { return !people.isEmpty }
        let known = Set(closed.dropFirst(mark.count).split(separator: ","))
        return people.contains { !known.contains(Substring($0.id)) }
    }

    var body: some View {
        // The stack stays while it is empty, because it carries the loading.
        VStack(alignment: .leading, spacing: 0) {
            if let requests, isOpen(requests.list.items) {
                FollowRequestsCard(requests: requests)
                    .padding(.horizontal, OnvoSpacing.lg)
                    .cardSurface()
                    .overlay(alignment: .topTrailing) {
                        Button {
                            Haptics.play(.tap)
                            closed = mark + requests.list.items.map(\.id).joined(separator: ",")
                        } label: {
                            Icon(.close, size: 14)
                                .foregroundStyle(OnvoColor.textSecondary)
                                .frame(width: 26, height: 26)
                                .background(OnvoColor.cardRaised, in: Circle())
                                .overlay { Circle().strokeBorder(OnvoColor.canvas, lineWidth: 2) }
                                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(tr("common.close"))
                        // On the corner, so that it covers nothing of the row.
                        .offset(x: 14, y: -14)
                    }
                    .padding(.top, OnvoSpacing.md)
                    .transition(.opacity)
            }
        }
        .onvoAnimation(value: requests?.list.items.map(\.id))
        .onvoAnimation(value: closed)
        .task {
            let current = requests ?? FollowRequestsModel(api: app.api)
            requests = current
            // Somebody may have been answered in the full list meanwhile.
            await current.list.refresh()
            for await _ in live.changes(of: .followRequests) { await current.list.refresh() }
        }
    }
}

extension View {
    /// Every tab goes back to where it was left, while the tab bar stays where it is.
    ///
    /// - Parameter fallback: scrolls to the start of the lists, where the system can not do more.
    func keepsPlace(of tab: ProfileTab, isCollapsed: Bool, fallback: @escaping () -> Void) -> some View {
        modifier(TabPlaces(tab: tab, isCollapsed: isCollapsed, fallback: fallback))
    }
}

private struct TabPlaces: ViewModifier {
    let tab: ProfileTab
    let isCollapsed: Bool
    let fallback: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.modifier(ScrolledTabPlaces(tab: tab, isCollapsed: isCollapsed, fallback: fallback))
        } else {
            content.onChange(of: tab) { if isCollapsed { fallback() } }
        }
    }
}

@available(iOS 18.0, *)
private struct ScrolledTabPlaces: ViewModifier {
    /// Changes with every frame of a scroll, so it is no state that draws anything.
    private final class Places {
        var current: CGFloat = 0
        var left: [ProfileTab: CGFloat] = [:]
    }

    let tab: ProfileTab
    let isCollapsed: Bool
    let fallback: () -> Void
    @State private var position = ScrollPosition()
    @State private var places = Places()

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                places.current = y
            }
            .onChange(of: tab) { old, new in
                // With the header on screen nothing needs to move, and other places are out of date.
                guard isCollapsed else { return places.left = [:] }
                places.left[old] = places.current
                if let y = places.left[new] { position.scrollTo(y: y) } else { fallback() }
            }
    }
}
