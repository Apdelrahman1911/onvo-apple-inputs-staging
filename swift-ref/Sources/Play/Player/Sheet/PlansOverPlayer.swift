import SwiftUI

extension View {
    /// The plans on top of what is open in the player, so that closing them leads back to
    /// exactly this place, with whatever a new plan has changed.
    func plansOverPlayer(isPresented: Binding<Bool>, entry: RoomEntryModel) -> some View {
        modifier(PlansOverPlayer(isPresented: isPresented, entry: entry))
    }
}

private struct PlansOverPlayer: ViewModifier {
    @Binding var isPresented: Bool
    let entry: RoomEntryModel
    @State private var isShown = false
    @Environment(\.playerLinks) private var links

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { _, wants in
                guard wants else { return isShown = false }
                // With another account the game starts over, so a guest sees them outside of it.
                if links?.session.hasAccount == true {
                    isShown = true
                } else {
                    isPresented = false
                    links?.openPlansAsGuest()
                }
            }
            .plansSheet(isPresented: $isShown, focus: PlayerLinks.voicePlans)
            .onChange(of: isShown) { _, isShown in
                guard !isShown else { return }
                isPresented = false
                Task { await entry.loadBenefits(isRefresh: true) }
            }
    }
}
