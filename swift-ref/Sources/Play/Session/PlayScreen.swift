import AVFoundation
import UIKit
import OnvoPlay

/// What a game in front changes about the device: rotation, the idle timer and the audio
/// category. All of it goes back when the game leaves the front or ends.
@MainActor
final class PlayScreen {
    /// The app itself is upright on iPhone and turns freely on iPad.
    static var restingOrientations: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait
    }

    private(set) var orientations = PlayScreen.restingOrientations
    private var earlierAudio: (category: AVAudioSession.Category, mode: AVAudioSession.Mode, options: AVAudioSession.CategoryOptions)?

    /// Nil when no game is in front. On iPad every game turns freely, like in the browser.
    static func orientations(for game: PlayGame.Orientation?) -> UIInterfaceOrientationMask {
        guard UIDevice.current.userInterfaceIdiom != .pad else { return .all }
        switch game {
        case nil, .portrait: return .portrait
        case .landscape: return .landscape
        case .any: return .allButUpsideDown
        }
    }

    func show(_ game: PlayGame.Orientation?, keepsAwake: Bool) {
        // A controller or a tilted phone does not count as a touch.
        ScreenAwake.set(.game, game != nil && keepsAwake)
        let wanted = Self.orientations(for: game)
        guard wanted != orientations else { return }
        orientations = wanted
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            // The system asks AppDelegate for the new mask and turns the screen when it has to.
            scene.windows.forEach { $0.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: wanted))
        }
    }

    /// Games mix with the player's own music, and the silent switch silences them.
    /// Room voice takes the session over while it is on.
    func takeAudio() {
        let audio = AVAudioSession.sharedInstance()
        guard earlierAudio == nil, audio.category != .playAndRecord else { return }
        earlierAudio = (audio.category, audio.mode, audio.categoryOptions)
        try? audio.setCategory(.ambient)
    }

    func returnAudio() {
        guard let earlierAudio else { return }
        self.earlierAudio = nil
        try? AVAudioSession.sharedInstance().setCategory(earlierAudio.category, mode: earlierAudio.mode, options: earlierAudio.options)
    }
}
