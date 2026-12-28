import AVKit
import SwiftUI

/// A video with the system's controls. It starts only when it is tapped, and stops when it
/// leaves the screen. The player goes with it: iOS plays only a few videos at a time, and a
/// list keeps the state of every row it showed.
struct VideoEmbed: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .background(.black)
            .task(id: url) { player = AVPlayer(url: url) }
            .onDisappear {
                player?.pause()
                player = nil
            }
    }
}
