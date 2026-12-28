import SwiftUI

/// The switch that shows public rooms on the own profile. The form of a new room has it, turned on,
/// until the first public room is opened with it. Later it is found among the settings of the profile.
struct PresenceOffer: View {
    @Binding var isOn: Bool

    private static let key = "onvo.rooms.presenceOffered"

    /// Nobody is asked twice, whatever they chose.
    static var isDecided: Bool { UserDefaults.standard.bool(forKey: key) }

    var body: some View {
        GroupedSection(tr("rooms.presence.heading"), isRaised: true) {
            ToggleRow(tr("rooms.presence.setting"), detail: tr("rooms.presence.setting.hint"), icon: .personCircle, isOn: $isOn)
        }
    }

    /// The room is being opened, and with it goes what the switch said.
    static func decide(_ shows: Bool, in store: SettingsStore) {
        UserDefaults.standard.set(true, forKey: key)
        guard shows else { return }
        // The room opens either way. A failure leaves the setting off, where it can be turned on.
        Task { try? await store.setShowsRoom(true) }
    }
}
