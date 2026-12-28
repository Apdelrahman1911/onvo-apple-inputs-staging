import SwiftUI

/// Where the viewer grows out of and shrinks back into. The shell presents the viewer, far away
/// from the ring that was tapped, so the ring leaves its place here on the way.
@MainActor
enum StoryDoor {
    struct Place: Equatable {
        let namespace: Namespace.ID
        /// The people of the row. The story on screen decides whose ring takes the viewer back.
        let people: Set<String>
    }

    /// Read by the viewer that opens now, which forgets it as soon as it is there. A link that
    /// opens the next one has no ring.
    private(set) static var place: Place?

    static func leave(_ next: Place) {
        // A picture that flies across the screen is what Reduce Motion is about.
        place = UIAccessibility.isReduceMotionEnabled ? nil : next
    }

    static func forget() { place = nil }
}

extension View {
    /// Marks a ring of the row.
    @ViewBuilder
    func storyDoor(_ person: String, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            matchedTransitionSource(id: person, in: namespace)
        } else {
            self
        }
    }

    /// Lets the viewer grow out of the ring of this person.
    @ViewBuilder
    func opensFromRing(_ person: String?, _ place: StoryDoor.Place?) -> some View {
        if #available(iOS 18.0, *), let place, let person {
            navigationTransition(.zoom(sourceID: person, in: place.namespace))
        } else {
            self
        }
    }
}
