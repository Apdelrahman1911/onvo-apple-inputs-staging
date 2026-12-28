import SwiftUI

/// A seal next to a name, drawn from the brand paths at any size.
struct BadgeSeal: View {
    private let mark: BadgeMark
    private let size: CGFloat

    init(_ mark: BadgeMark, size: CGFloat = 18) {
        self.mark = mark
        self.size = size
    }

    /// For places that show the artwork itself, such as the badge picker.
    init(_ art: BadgeArtwork, size: CGFloat = 18) {
        self.init(BadgeMark(art), size: size)
    }

    @ViewBuilder
    var body: some View {
        if let business = mark.business {
            Avatar(url: business.avatarUrl.map { $0.hasSuffix("#business") ? $0 : $0 + "#business" }, name: business.name, size: size)
                .accessibilityElement()
                .accessibilityLabel(mark.title)
                .accessibilityAddTraits(.isImage)
        } else {
            seal
        }
    }

    private var seal: some View {
        ZStack {
            ForEach(Array(BadgeShape.layers(of: mark.artwork).enumerated()), id: \.offset) { index, shape in
                shape.fill(index == 1 ? mark.artwork.glyphColor : mark.artwork.sealColor, style: FillStyle(eoFill: true))
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(mark.title)
        .accessibilityAddTraits(.isImage)
    }
}

extension BadgeMark {
    /// What the seal says, for VoiceOver and for the explanation under a profile name.
    @MainActor var title: String { tr("badge.\(meaning.rawValue)", ["name": business?.name ?? ""]) }
}

extension BadgeArtwork {
    var sealColor: Color {
        switch self {
        case .plus: Color(light: 0x076ECA, dark: 0x79BEFF)
        case .creator, .onvo, .play: OnvoColor.action
        case .arcade, .crown: Color(light: 0xA05900, dark: 0xFFD167)
        case .business, .crew: Color(light: 0xD48A00, dark: 0xFFC52E)
        }
    }

    var glyphColor: Color {
        switch self {
        case .plus: Color(light: 0xFFFFFF, dark: 0x001C37)
        case .creator, .onvo, .play: OnvoColor.onAction
        case .arcade, .crown, .business, .crew: Color(light: 0xFFFFFF, dark: 0x361E00)
        }
    }
}

/// One layer of a seal. The brand mark in it reads the same in both directions.
struct BadgeShape: Shape {
    private let path: Path

    private init(_ text: String) {
        path = Path(SVGPath(text)?.steps ?? [])
    }

    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    func path(in rect: CGRect) -> Path {
        path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / BadgeArtwork.canvas, y: rect.height / BadgeArtwork.canvas))
    }

    /// Read once: names with seals are in every row of every list.
    private static let all = Dictionary(uniqueKeysWithValues: BadgeArtwork.allCases.map { ($0, $0.layers.map(BadgeShape.init)) })

    static func layers(of art: BadgeArtwork) -> [BadgeShape] { all[art] ?? [] }
}

extension Path {
    init(_ steps: [SVGPath.Step]) {
        self.init { path in
            for step in steps {
                switch step {
                case .move(let point): path.move(to: point)
                case .line(let point): path.addLine(to: point)
                case .quad(let point, let control): path.addQuadCurve(to: point, control: control)
                case .cubic(let point, let first, let second): path.addCurve(to: point, control1: first, control2: second)
                case .close: path.closeSubpath()
                }
            }
        }
    }
}
