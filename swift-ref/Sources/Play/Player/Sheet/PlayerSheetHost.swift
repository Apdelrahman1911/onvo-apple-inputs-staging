import SwiftUI

/// Presents what is open above the game. One sheet for everything, so that changing from
/// the room to the chat or a player does not close and open a sheet.
struct PlayerSheetHost: View {
    let ui: PlayerUI
    @Environment(PlayCenter.self) private var play
    @State private var detent = PresentationDetent.medium
    /// High enough for the choices of a new room, and the game still shows above it.
    private static let offer = PresentationDetent.fraction(0.72)
    /// As high as it goes. At its full height the system makes a sheet solid, in the gray of our cards, and the game behind it
    /// is gone. Just below that it stays glass.
    private static let tall: PresentationDetent = if #available(iOS 26.0, *) { .fraction(0.985) } else { .large }
    /// Stays on the sheet while it slides away.
    @State private var last = PlayerPanel.room

    private var session: PlaySession { ui.session }

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .sheet(isPresented: Binding(get: { isShown }, set: { if !$0, isShown { session.panel = nil } })) {
                PlayerPanelView(ui: ui, panel: session.panel ?? last)
                    .presentationDetents([.medium, Self.offer, Self.tall], selection: $detent)
                    .presentationDragIndicator(.visible)
                    .modifier(PanelBackground())
                    .environment(\.isOnBlur, true)
                    .preferredColorScheme(.dark)
                    .tint(OnvoColor.text)
                    #if DEBUG
                    // The picture of the voice shows who is talking.
                    .task { if DemoMode.room == .voice { try? await Task.sleep(for: .seconds(1)); detent = Self.tall } }
                    #endif
            }
            .onChange(of: session.panel, initial: true) { _, panel in
                // Every sheet starts low, so that the game stays visible.
                if let panel { last = panel } else { detent = .medium }
                if session.isRoomOffered { detent = Self.offer }
            }
            .onChange(of: ui.isWriting) { _, isWriting in
                if isWriting, isShown { detent = Self.tall }
            }
    }

    /// The side panel stands beside a game in front. Above a minimized one there is only the
    /// sheet. An invitation that the game itself asked for is a sheet of its own everywhere.
    private var isShown: Bool {
        guard let panel = session.panel else { return false }
        return !ui.usesSidePanel || (panel == .invite && ui.back == nil) || play.stage != .fullScreen
    }
}

/// The system's glass from iOS 26, a dark blur before.
private struct PanelBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content } else { content.presentationBackground(.thickMaterial) }
    }
}
