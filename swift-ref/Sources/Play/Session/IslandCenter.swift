import ActivityKit
import OnvoPlay
import UIKit

/// Keeps the room in the Dynamic Island and on the lock screen. The system hides it by itself while the app is in front.
@MainActor
final class IslandCenter {
    /// Everything one update needs, besides the pictures.
    private struct Scene: Equatable {
        let attributes: [String]
        var state: IslandRoom.ContentState
        let cover: URL?
        let faces: [URL]
    }

    private unowned let play: PlayCenter
    private var activity: Activity<IslandRoom>?
    private var shown: Scene?
    /// Pictures that the widget can read, by their address.
    private var stored: Set<URL> = []
    private var loading: Set<URL> = []
    private var work: Task<Void, Never>?

    /// Faces next to each other, as many as there is room for.
    private static let faces = 3
    /// Without news for this long the app does not run any more.
    private static let freshness: TimeInterval = 20 * 60

    init(play: PlayCenter) {
        self.play = play
        // What an earlier run of the app left behind belongs to a room that is over for this phone.
        for old in Activity<IslandRoom>.activities { Task { await old.end(nil, dismissalPolicy: .immediate) } }
        RoomButtons.press = { [weak self] in await self?.pressed($0) }
        follow()
    }

    /// The app is in front, which is the only time that one may begin.
    func appIsInFront() { apply(scene()) }

    // MARK: Following

    private func follow() {
        let next = withObservationTracking { scene() } onChange: { [weak self] in
            // Called before the change. Several at once lead to one look.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                self?.follow()
            }
        }
        apply(next)
    }

    private func scene() -> Scene? {
        guard let session = play.session, let room = session.room else { return nil }
        let voice = session.voice, people = session.faces
        let mic: IslandRoom.Mic? = room.isAudible && room.audience.canSpeak ? voice.mic == .live ? .live : .off : nil
        let state = IslandRoom.ContentState(
            game: PlayerText.title(of: session.game), room: room.name, seats: PlayerText.fraction(room.listing.occupied, room.listing.capacity),
            mic: mic, isTalking: !voice.speaking.subtracting([room.selfID]).isEmpty, deadline: play.closesAt,
            words: IslandRoom.Words(mute: tr("player.island.mute"), speak: tr("player.island.speak"), leave: tr("player.island.leave"),
                                      back: tr("player.island.back")),
            isRTL: L.shared.locale.isRTL)
        return Scene(attributes: [session.game.id, room.id], state: state, cover: URL(string: session.game.cover ?? ""),
                     faces: people.prefix(Self.faces).compactMap { URL(string: $0.avatarUrl ?? "") })
    }

    // MARK: Showing

    private func apply(_ next: Scene?) {
        guard var next else { return end() }
        // Only pictures that are there. The others follow with an update of their own.
        next.state.cover = next.cover.flatMap { stored.contains($0) ? SharedPictures.name($0) : nil }
        next.state.faces = next.faces.filter(stored.contains).map(SharedPictures.name)
        load([next.cover].compactMap { $0 }, side: 54 * SharedPictures.scale)
        load(next.faces, side: 32 * SharedPictures.scale)
        guard next != shown || activity == nil else { return }
        if let shown, shown.attributes != next.attributes { end() }
        let content = ActivityContent(state: next.state, staleDate: next.state.deadline ?? Date(timeIntervalSinceNow: Self.freshness))
        if let activity {
            shown = next
            let before = work
            work = Task {
                await before?.value
                await activity.update(content)
            }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled, UIApplication.shared.applicationState != .background {
            activity = try? Activity.request(attributes: IslandRoom(game: next.attributes[0], room: next.attributes[1]), content: content)
            shown = activity == nil ? nil : next
        }
        play.session?.voice.isShownInIsland = activity != nil
    }

    private func end() {
        guard let activity else { return }
        self.activity = nil
        shown = nil
        stored = []
        let before = work
        work = Task {
            await before?.value
            await activity.end(nil, dismissalPolicy: .immediate)
            SharedStore.removeAll(.pictures)
        }
    }

    // MARK: Pictures

    private func load(_ urls: [URL], side: CGFloat) {
        for url in urls where !stored.contains(url) && loading.insert(url).inserted {
            Task {
                defer { loading.remove(url) }
                guard let target = ImageTarget(size: CGSize(width: side, height: side), scale: 1),
                      let data = try? await ImagePipeline.shared.image(for: ImageRequest(url: url, target: target)).image.square(side)?.jpegData(compressionQuality: 0.85)
                else { return }
                guard SharedStore.set(data, for: SharedPictures.name(url), of: .pictures) else { return }
                stored.insert(url)
                apply(scene())
            }
        }
    }

    // MARK: Buttons

    private func pressed(_ button: RoomButtons.Button) async {
        guard let session = play.session, session.room != nil else { return end() }
        switch button {
        case .mute: if session.voice.mic != .off { session.voice.toggleMic() }
        case .speak:
            play.expand()
            // The phone gives the microphone only to an app in front.
            for _ in 0 ..< 20 where UIApplication.shared.applicationState != .active { try? await Task.sleep(for: .milliseconds(100)) }
            if session.voice.mic == .off, session.voice.canSpeak { session.voice.toggleMic() }
        case .leave: play.close()
        }
        apply(scene())
    }
}

private extension UIImage {
    /// The middle of it, in exactly as many pixels. A widget shows no picture at all that is larger than its place.
    func square(_ side: CGFloat) -> UIImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = side / min(size.width, size.height), fitted = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            draw(in: CGRect(origin: CGPoint(x: (side - fitted.width) / 2, y: (side - fitted.height) / 2), size: fitted))
        }
    }
}
