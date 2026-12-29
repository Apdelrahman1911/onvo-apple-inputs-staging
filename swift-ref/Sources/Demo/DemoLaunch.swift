#if DEBUG
import MindwireChatCore
import OnvoPlay
import UIKit

/// Does what the launch arguments ask for once the app is on screen: a sheet, or a game in a room.
@MainActor
enum DemoLaunch {
    static func show(in app: AppModel) async {
        let plays = DemoMode.link?.path.hasSuffix("/play") == true
        guard DemoMode.sheet != nil || DemoMode.room != nil || DemoMode.build != nil || DemoMode.tab != nil || plays else { return }
        guard await until({ app.router.isReady }) else { return }
        // The first screen is drawn, and a link has pushed its page.
        try? await Task.sleep(for: .milliseconds(700))
        if let tab = DemoMode.tab.flatMap(AppTab.init(rawValue:)) { app.router.open(nil, in: tab) }
        if let room = DemoMode.room {
            await play(room, in: app)
        } else if let build = DemoMode.build {
            await show(build, in: app)
        } else if let sheet = DemoMode.sheet {
            await present(sheet, in: app)
        } else if await until({ app.play.session?.phase == .running }) {
            try? await Task.sleep(for: .seconds(3))
            reportReady()
        }
    }

    // MARK: Build chats

    private static func show(_ part: DemoMode.Build, in app: AppModel) async {
        let desk = BuildDesk.of(app)
        await desk.load()
        switch part {
        case .chats: app.router.open(.buildChats, in: .build)
        case .chat: app.router.open(.buildChat(id: "demo-coastline"), in: .build)
        case .ask, .done:
            let idea = tr(IdeaPreset.wave.textKey)
            guard let session = try? await desk.start(idea, picture: nil, basedOn: nil) else { return }
            app.router.open(.buildChat(id: session.id), in: .build)
            let chat = desk.chat(for: session)
            guard await until({ !chat.pendingPrompts.isEmpty }), let question = chat.pendingPrompts.first else { return }
            if part == .done { await chat.respond(to: question, with: .init(options: ["friends"], text: "")) }
        }
    }

    // MARK: Sheets

    private static func present(_ sheet: DemoMode.Sheet, in app: AppModel) async {
        let game = try? await app.api.games.card(DemoMode.game)
        let next: AppSheet
        switch sheet {
        case .compose:
            let text = L.shared.locale == .ar ? "مين يسابقني إلى المنارة الليلة؟" : "Who races me to the lighthouse tonight?"
            next = .compose(ComposeDraft(text: text, game: game))
        case .story: next = .composeStory(StoryDraft(photos: photos()))
        case .storyStart: next = .composeStory(StoryDraft())
        case .storyArt: next = .composeStory(StoryDraft(photos: Array(photos().prefix(1)), art: portraitArt))
        case .storyText: next = .composeStory(StoryDraft(game: game, art: art))
        case .createRoom: next = .createRoom(game.map { GameTarget($0) })
        // The sheet itself goes on to the first picture.
        case .shareGame, .sharePicture:
            guard let game else { return }
            next = .shareGame(game, room: nil)
        case .shareLink:
            guard let me = try? await app.api.users.profile(idOrUsername: "layla") else { return }
            next = .share(.messageLink(me.author))
        case .plans: next = .membership(nil)
        case .gift:
            guard let friend = try? await app.api.users.profile(idOrUsername: "leo") else { return }
            next = .gift(friend.author)
        case .giftArrival: next = .giftArrival("demo")
        case .pin:
            guard let game else { return }
            next = .pinGame(game)
        case .creator: next = .membership(MembershipFocus(plan: .creator))
        case .welcome:
            app.session.membership.welcome = DemoMode.plan == .free ? .creator : .plus
            next = .membership(nil)
        }
        // Plans open without an account too.
        if case .membership = next { return app.router.present(next) }
        app.router.asMember(.general) { app.router.present(next) }
    }

    /// A little of everything that can lie on a story.
    private static var art: StoryArt {
        func wave(_ brush: StoryStroke.Brush, _ color: UInt32, _ y: Double) -> StoryStroke {
            var stroke = StoryStroke(brush: brush, color: color, width: 8, from: CGPoint(x: 60, y: y))
            for x in stride(from: 64.0, through: 330, by: 4) { stroke.add(CGPoint(x: x, y: y + sin(x / 18) * 13)) }
            return stroke
        }
        var art = StoryArt()
        art.look = .vivid
        art.strokes = [wave(.neon, 0xC1FB55, 470)]
        art.items = [
            StoryItem(.text(StoryText(words: DemoWords.say("one more lap\nbefore dark", "لفة أخيرة\nقبل الليل"), face: .modern, plate: .solid)),
                      at: CGPoint(x: 195, y: 150), angle: -0.05),
            StoryItem(.badge(.letsPlay, words: StoryBadge.letsPlay.words), at: CGPoint(x: 150, y: 545), angle: -0.06),
            StoryItem(.mention("maya", .none), at: CGPoint(x: 112, y: 250), scale: 0.8, angle: 0.04),
            StoryItem(.clock(Date(timeIntervalSince1970: 1_766_686_500), .day), at: CGPoint(x: 312, y: 560), scale: 0.8, angle: 0.08),
            StoryItem(.emoji("🔥"), at: CGPoint(x: 335, y: 108), scale: 0.8),
        ]
        return art
    }

    /// A line drawn around a head by hand, a few words and a friend: little enough that the face stays free.
    private static var portraitArt: StoryArt {
        func halo(_ grow: Double, from start: Double, to end: Double) -> StoryStroke {
            func point(_ angle: Double) -> CGPoint {
                let wobble = 1 + 0.018 * sin(angle * 5 + grow)
                return CGPoint(x: 200 + cos(angle) * (158 + grow) * wobble, y: 272 - sin(angle) * (196 + grow) * wobble)
            }
            var stroke = StoryStroke(brush: .neon, color: 0xC1FB55, width: 6, from: point(start))
            for step in 1...120 { stroke.add(point(start + (end - start) * Double(step) / 120)) }
            return stroke
        }
        var art = StoryArt()
        art.strokes = [halo(0, from: 3.75, to: -0.55)]
        art.items = [
            StoryItem(.text(StoryText(words: DemoWords.say("who’s up tonight?", "مين معي الليلة؟"), face: .modern, plate: .solid)), at: CGPoint(x: 195, y: 520), angle: -0.03),
            StoryItem(.mention("maya", .none), at: CGPoint(x: 278, y: 590), scale: 0.8, angle: 0.04),
        ]
        return art
    }

    /// The pictures of the first stories that are photos.
    private static func photos() -> [StoryComposerModel.PhotoSource] {
        struct Story: Decodable {
            let image_url: URL?
            let media: Media?
            struct Media: Decodable {}
        }
        let stories = (try? DemoServer.shared.value("/stories") as [Story]) ?? []
        return stories.filter { $0.media == nil }.compactMap(\.image_url).prefix(3).map { url in
            { UIImage(data: DemoServer.shared.answer(URLRequest(url: url)).body) }
        }
    }

    // MARK: A game in a room

    private static func play(_ part: DemoMode.Room, in app: AppModel) async {
        guard let game = try? await app.api.games.card(DemoMode.game),
              let rooms: [RoomListing] = try? DemoServer.shared.value("/games/\(game.id)/rooms"), let room = rooms.first else { return }
        if part == .host { app.play.createRoom(RoomOptions(name: room.name), in: game) } else { app.play.join(room: room.id, of: game) }
        guard await until({ app.play.session?.voice.link == .connected }), let session = app.play.session else { return }
        // Long enough for a few lines of the chat.
        try? await Task.sleep(for: .seconds(part == .chat ? 7 : 4.5))
        switch part {
        case .game: break
        case .people, .host: session.panel = .room
        case .voice:
            session.voice.toggleMic()
            session.panel = .room
        case .chat: session.panel = .chat
        }
        if part != .game { try? await Task.sleep(for: .seconds(1.2)) }
        reportReady()
    }

    // MARK: Waiting

    /// A game never holds still. This line tells the script that takes the pictures when to do so.
    private static func reportReady() { FileHandle.standardError.write(Data("ONVO-DEMO READY\n".utf8)) }

    private static func until(_ isTrue: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if isTrue() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }
}
#endif
