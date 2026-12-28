import SwiftUI

/// The art in the scenes of the plans. It is part of the app, so it is there at once and is never a random game of the Store.
enum PlanArt: String {
    case neonShop = "NeonShop", climb = "Climb", neonStreet = "NeonStreet", road = "Road", forest = "Forest", theDeep = "TheDeep"
    /// The themes for profiles.
    case ember = "Ember", candy = "Candy", royal = "Royal"
}

struct PlanCover: View {
    private let art: PlanArt

    init(_ art: PlanArt) { self.art = art }

    var body: some View {
        Color.clear
            .overlay { Image("Plans/\(art.rawValue)").resizable().interpolation(.high).scaledToFill() }
            .clipped()
    }
}
