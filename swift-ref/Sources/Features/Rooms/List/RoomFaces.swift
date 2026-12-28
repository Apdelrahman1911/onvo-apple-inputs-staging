import SwiftUI

/// The people of a room as one round group, with the flag of the host on it.
///
/// The gaps are cut out of the faces, so the group can stand on any color and on art. VoiceOver skips it:
/// the row says who and how many.
struct RoomFaces: View {
    private let faces: [RoomCluster.Face]
    private let country: OnvoCountry?
    private let size: CGFloat

    private static let gap: CGFloat = 2

    init(_ item: RoomItem, size: CGFloat = 54) {
        self.init(RoomCluster.faces(item.people ?? [], occupied: item.room.occupied), country: item.room.creatorCountry, size: size)
    }

    init(_ faces: [RoomCluster.Face], country: String?, size: CGFloat) {
        self.faces = faces
        self.country = country.flatMap { OnvoCountry.byCode[$0.uppercased()] }
        self.size = size
    }

    var body: some View {
        ZStack {
            ForEach(Array(faces.enumerated()), id: \.offset) { index, face in
                let place = place(of: index)
                piece(place.diameter, place.alignment, shape: face.shape) { RoomFaceView(face: face, size: place.diameter) }
            }
            if faces.isEmpty {
                Circle().fill(OnvoColor.fill).overlay { Icon(.door, size: size * 0.42).foregroundStyle(OnvoColor.textTertiary) }
            }
            if let country {
                piece(flagSize, flagPlace, shape: AvatarShape()) { CountryFlag(country, size: flagSize) }
            }
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .accessibilityHidden(true)
    }

    private var flagSize: CGFloat { max((size * 0.33).rounded(), 16) }

    /// Where it covers no face: on the edge, or in the middle between them.
    private var flagPlace: Alignment {
        switch faces.count {
        case 0, 1: .bottomTrailing
        case 2: .bottomLeading
        default: .center
        }
    }

    private func place(of index: Int) -> (diameter: CGFloat, alignment: Alignment) {
        switch faces.count {
        case 1: (size, .center)
        case 2: (size * 0.64, index == 0 ? .topLeading : .bottomTrailing)
        case 3: (size * 0.48, [.top, .bottomLeading, .bottomTrailing][index])
        default: (size * 0.48, [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing][index])
        }
    }

    private func piece(_ diameter: CGFloat, _ alignment: Alignment, shape: AvatarShape, @ViewBuilder _ content: () -> some View) -> some View {
        ZStack {
            shape
                .frame(width: diameter + 2 * Self.gap, height: diameter + 2 * Self.gap)
                .blendMode(.destinationOut)
            content()
        }
        .frame(width: diameter, height: diameter)
        .frame(width: size, height: size, alignment: alignment)
    }
}

private extension RoomCluster.Face {
    var shape: AvatarShape { if case .person(let person) = self { AvatarShape(person.avatarUrl) } else { AvatarShape() } }
}

/// One person of a room: their face, a neutral one, or how many more there are.
struct RoomFaceView: View {
    let face: RoomCluster.Face
    let size: CGFloat

    var body: some View {
        switch face {
        case .person(let person):
            Avatar(url: person.avatarUrl, name: person.name, size: size)
        case .neutral:
            circle.overlay { Icon(.person, filled: true, size: size * 0.5).foregroundStyle(OnvoColor.textTertiary) }
        case .more(let count):
            circle.overlay {
                Text(verbatim: "+\(count)")
                    .font(OnvoFont.font(.semibold, size: size * 0.42))
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.textSecondary)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
    }

    private var circle: some View { Circle().fill(OnvoColor.fillPressed).frame(width: size, height: size) }
}

#if DEBUG
#Preview("One to eight") {
    let people = ["Isla", "Omar", "Mina", "Leo"].enumerated().map { RoomFace(isHost: $0.offset == 0, username: $0.element) }
    return VStack(alignment: .leading, spacing: 16) {
        ForEach(Array(RoomSamples.items.enumerated()), id: \.offset) { index, item in
            RoomFaces(RoomItem(game: item.game, room: item.room, people: Array(people.prefix(index))))
        }
    }
    .padding()
}
#endif
