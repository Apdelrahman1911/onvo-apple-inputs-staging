import SwiftUI

/// The example people of ONVO, the same as on the website. They stand wherever a page shows how something looks, so that
/// nobody finds a stranger there. Their pictures are part of the app.
enum SamplePerson: String, CaseIterable, Sendable {
    case maya, leo, kenji, luna, tariq, sana, ava, diego

    @MainActor
    var name: String {
        switch L.shared.locale.rawValue {
        case "ar", "fa", "ur":
            switch self {
            case .maya: "مايا لين"
            case .leo: "ليو"
            case .kenji: "كينجي"
            case .luna: "لونا"
            case .tariq: "طارق"
            case .sana: "سنا"
            case .ava: "آفا"
            case .diego: "دييغو"
            }
        default:
            switch self {
            case .maya: "Maya Lin"
            case .leo: "Leo Byrne"
            case .kenji: "Kenji"
            case .luna: "Luna Reyes"
            case .tariq: "Tariq"
            case .sana: "Sana Rahimi"
            case .ava: "Ava Stone"
            case .diego: "Diego"
            }
        }
    }
}

struct SampleFace: View {
    private let person: SamplePerson
    private let size: CGFloat

    init(_ person: SamplePerson, size: CGFloat) { (self.person, self.size) = (person, size) }

    var body: some View {
        Image("person_\(person.rawValue)")
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay { Circle().strokeBorder(OnvoColor.artEdge, lineWidth: 0.5) }
            .accessibilityHidden(true)
    }
}
