import SwiftUI

/// Who opened the room, and every seat of it. Somebody who does not show themselves has a neutral face,
/// and a free seat is a plus that invites somebody to it.
struct RoomPreviewPeople: View {
    let room: Room
    /// Nil when the service said nothing about people, and then nothing is said about the host.
    let people: [RoomFace]?
    let invite: () -> Void
    @Environment(AppModel.self) private var app

    private static let face: CGFloat = 48

    private var host: RoomFace? { people?.first(where: \.isHost) }
    private var namesHost: Bool { people != nil && room.occupied > 0 && !room.requiresCode }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            if let host {
                Button { open(host) } label: { row(host) }
                    .buttonStyle(.pressable)
                    .modifier(FaceMenu(person: host))
            } else if namesHost {
                row(nil)
            }
            seats
        }
        .padding(OnvoSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(isRaised: true)
    }

    private func row(_ host: RoomFace?) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            RoomFaces([host.map(RoomCluster.Face.person) ?? .neutral], country: room.creatorCountry, size: Self.face)
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("rooms.host.by")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                Text(verbatim: host.map { "\u{2068}\($0.name)\u{2069}" } ?? tr("rooms.host.anonymous"))
                    .onvoFont(.headline)
                    .foregroundStyle(OnvoColor.text)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if host != nil { Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func open(_ person: RoomFace) { app.router.open(.profile(ProfileTarget(handle: person.username))) }

    private var seats: some View {
        SeatCircles(people: people ?? [], occupied: room.occupied, capacity: room.capacity, open: open, invite: invite)
    }
}

/// The system's menu of a long press. The directory sends no account ID, so following is on the profile.
private struct FaceMenu: ViewModifier {
    let person: RoomFace
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content
            .contentShape(.contextMenuPreview, RoundedRectangle.onvo(OnvoRadius.lg))
            .contextMenu {
                Button { app.router.open(.profile(ProfileTarget(handle: person.username))) } label: {
                    Label(tr("player.member.viewProfile"), onvo: .person)
                }
                if app.isMember, app.status?.user.username != person.username {
                    Button { app.router.open(.direct(ChatPeer(handle: person.username))) } label: { Label(tr("dm.message"), onvo: .chat) }
                }
                ShareLink(item: ProfileAddress.url(person.username, site: OnvoConfig.webBaseURL)) {
                    Label(tr("profile.share"), onvo: .share)
                }
            }
    }
}

/// Even rows: up to eight seats stand in one, and more of them in two. Eight still fit on the smallest phone.
private struct SeatRow {
    let count: Int
    let size: CGFloat
    let gap: CGFloat

    init(seats: Int) {
        count = seats <= 8 ? max(seats, 1) : seats <= 12 ? 6 : 8
        size = count <= 6 ? 42 : count == 7 ? 38 : 33
        gap = count <= 6 ? 8 : 6
    }

    var width: CGFloat { CGFloat(count) * size + CGFloat(count - 1) * gap }
}

/// Every seat as a circle: the faces of who is here, and a plus for each free one that invites somebody to it.
struct SeatCircles: View {
    let people: [RoomFace]
    let occupied: Int
    let capacity: Int
    /// A locked room takes nobody, so its free seats are locks.
    var isLocked = false
    let open: (RoomFace) -> Void
    let invite: () -> Void

    var body: some View {
        let seats = RoomCluster.seats(people, occupied: occupied, capacity: capacity)
        let row = SeatRow(seats: seats.count)
        FlowLayout(spacing: row.gap, lineSpacing: row.gap) {
            ForEach(Array(seats.enumerated()), id: \.offset) { _, face in
                switch face {
                case .person(let person):
                    // Up to the next face, so that a tap and a long press reach the same person.
                    Button { open(person) } label: {
                        RoomFaceView(face: .person(person), size: row.size).padding(row.gap / 2).contentShape(Rectangle())
                    }
                        .buttonStyle(.pressable)
                        .modifier(FaceMenu(person: person))
                        .padding(-row.gap / 2)
                        .transition(.scale.combined(with: .opacity))
                case .some(let face):
                    RoomFaceView(face: face, size: row.size).transition(.scale.combined(with: .opacity))
                case nil:
                    Button(action: invite) {
                        Icon(isLocked ? .lock : .plus, filled: isLocked, size: row.size * (isLocked ? 0.38 : 0.46))
                            .foregroundStyle(isLocked ? OnvoColor.danger : OnvoColor.textSecondary)
                            .contentTransition(.opacity)
                            .frame(width: row.size, height: row.size)
                            .background(isLocked ? OnvoColor.dangerSoft : OnvoColor.fill, in: Circle())
                    }
                    .buttonStyle(.pressable)
                    .disabled(isLocked)
                }
            }
        }
        .frame(maxWidth: row.width, alignment: .leading)
        .onvoAnimation(value: seats)
        .onvoAnimation(value: isLocked)
        // The numbers stand above and Invite has a button of its own, so VoiceOver reads only the names here.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names)
        .accessibilityHidden(names.isEmpty)
    }

    private var names: String { people.map(\.name).joined(separator: ", ") }
}
