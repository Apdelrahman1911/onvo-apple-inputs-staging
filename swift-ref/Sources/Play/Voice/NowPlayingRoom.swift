import MediaPlayer
import UIKit

/// Shows the room on the lock screen, in the Dynamic Island and in Control Center.
///
/// Its one button is pause and play, and headphones send the same command. Whoever presses
/// it wants quiet, so pause closes the microphone and silences everybody. The seat stays in
/// the room, because leaving a game from a lock screen would be a surprise, and play brings
/// the voices back. The microphone is never opened from here: that takes a tap in the app.
@MainActor
final class NowPlayingRoom {
    struct Content: Equatable {
        let game: String
        let room: String
        let coverURL: URL?
    }

    var onPause: ((Bool) -> Void)?

    private var content: Content?
    private var isPaused = false
    private var artwork: MPMediaItemArtwork?
    private var artworkURL: URL?
    private var loading: Task<Void, Never>?
    private var targets: [(command: MPRemoteCommand, token: Any)] = []

    private static let coverSide: CGFloat = 600

    /// - Parameter content: nil takes everything away.
    func show(_ content: Content?, isPaused: Bool) {
        guard content != self.content || isPaused != self.isPaused else { return }
        self.content = content
        self.isPaused = isPaused
        guard let content else { return clear() }
        if targets.isEmpty { addCommands() }
        loadCover(content.coverURL)
        publish()
    }

    private func publish() {
        guard let content else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: content.game,
            MPMediaItemPropertyArtist: content.room,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            // Live: there is no position to show and nothing to seek in.
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: isPaused ? 0.0 : 1.0,
        ]
        info[MPMediaItemPropertyArtwork] = artwork
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPaused ? .paused : .playing
    }

    private func clear() {
        loading?.cancel()
        loading = nil
        artwork = nil
        artworkURL = nil
        for target in targets {
            target.command.removeTarget(target.token)
            target.command.isEnabled = false
        }
        targets = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    // MARK: Commands

    private func addCommands() {
        let center = MPRemoteCommandCenter.shared()
        add(center.pauseCommand) { _ in true }
        add(center.playCommand) { _ in false }
        add(center.togglePlayPauseCommand) { !$0 }
        // Everything without a meaning in a room is off, or the system would draw it.
        let others = [center.stopCommand, center.nextTrackCommand, center.previousTrackCommand, center.skipForwardCommand,
                      center.skipBackwardCommand, center.seekForwardCommand, center.seekBackwardCommand,
                      center.changePlaybackPositionCommand, center.changePlaybackRateCommand]
        for command in others { command.isEnabled = false }
    }

    /// - Parameter next: whether the room is paused after the command, given whether it is now.
    private func add(_ command: MPRemoteCommand, next: @escaping @Sendable (Bool) -> Bool) {
        command.isEnabled = true
        let token = command.addTarget { @Sendable [weak self] _ in
            // The system does not promise a thread.
            Task { @MainActor in
                guard let self, self.content != nil else { return }
                self.onPause?(next(self.isPaused))
            }
            return .success
        }
        targets.append((command, token))
    }

    // MARK: Cover

    private func loadCover(_ url: URL?) {
        guard url != artworkURL else { return }
        loading?.cancel()
        artworkURL = url
        artwork = nil
        guard let url, let target = ImageTarget(size: CGSize(width: Self.coverSide, height: Self.coverSide), scale: 1) else { return }
        loading = Task { [weak self] in
            guard let image = try? await ImagePipeline.shared.image(for: ImageRequest(url: url, target: target)).image,
                  let self, !Task.isCancelled, self.artworkURL == url else { return }
            self.artwork = Self.artwork(image)
            self.publish()
        }
    }

    /// Outside the main actor on purpose: the system asks for the picture on its own thread.
    private nonisolated static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
