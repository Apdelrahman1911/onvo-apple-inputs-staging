import Foundation

/// Runs the real app on recorded answers, without a server or an account: for previews of the
/// store, for screenshots and for interface tests. Debug builds only.
///
///     --demo                                     starts signed in
///     --demo -demo.open onvo://games/mosslight   opens a link, like a tapped one
///     --demo -demo.user guest                    looks around without an account
///     --demo -demo.user signedOut                the first screen of a new phone, without links
///     --demo -demo.user ended                    a guest whose login the server just ended
///     --demo -demo.plan free                     a member without a plan, `soon`: Creator is not sold yet, or `creator`: has it
///     --demo -demo.scenario empty|error|slow     what every list answers
///     --demo -demo.scenario quiet                nobody has a room open
///     --demo -demo.open onvo://games/mosslight/play   plays the recorded game
///     --demo -demo.room game|people|voice|chat|host    plays it in a room with friends, voice and chat
///     --demo -demo.sheet compose|story|createRoom|shareGame|sharePicture|shareLink|plans|gift|giftArrival|pin   opens a sheet, over the link
///     --demo -demo.build chats|chat|ask|done     opens the build chats
///     --demo -demo.gallery controls              one page of the component or media gallery
///     -onvo_lang ar -onvo_theme dark             the app's own settings
enum DemoMode {
    static let isActive: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--demo")
        #else
        return false
        #endif
    }()

    enum Scenario: String { case normal, empty, error, slow, quiet }

    static var scenario: Scenario { value("demo.scenario").flatMap(Scenario.init) ?? .normal }
    enum User: String { case member, guest, signedOut, ended }

    static var user: User { value("demo.user").flatMap(User.init) ?? .member }
    /// The recorded member has Plus.
    enum Plan: String { case plus, creator, free, soon }

    static var plan: Plan { value("demo.plan").flatMap(Plan.init) ?? .plus }
    /// The link to open once the app is there.
    static var link: URL? { value("demo.open").flatMap(URL.init) }

    /// A sheet to open over whatever the app starts with.
    enum Sheet: String { case compose, story, storyStart, storyArt, storyText, createRoom, shareGame, sharePicture, shareLink, plans, creator, welcome, gift, giftArrival, pin }

    /// The game of the sheets and of the room.
    static var game: String { value("demo.game") ?? "mosslight" }

    static var sheet: Sheet? { value("demo.sheet").flatMap(Sheet.init) }
    /// The build chats: the list, an old chat, or a new one that has just asked or finished.
    enum Build: String { case chats, chat, ask, done }

    static var build: Build? { value("demo.build").flatMap(Build.init) }
    /// A game in a room, with nothing over it or with one part of the player open.
    enum Room: String { case game, people, voice, chat, host }

    static var room: Room? { value("demo.room").flatMap(Room.init) }

    /// `-demo.nameless 1`: the purchase of a guest opened this account, and it has no login yet.
    static var isNameless: Bool { isActive && value("demo.nameless") != nil }

    /// `-demo.tab you`: starts with this tab.
    static var tab: String? { isActive ? value("demo.tab") : nil }

    /// `-demo.business`: Kenji is a studio, and Maya belongs to it.
    static var hasBusiness: Bool { value("demo.business") != nil }

    /// `-demo.theme tide`: every chat has it. With `-demo.themes` the themes are open to choose from.
    static var theme: String? { isActive ? value("demo.theme") : nil }
    static var showsThemes: Bool { isActive && value("demo.themes") != nil }

    /// `-demo.push 1`: notifications from four people, a few seconds after the start.
    static var sendsPushes: Bool { isActive && value("demo.push") != nil }

    /// `-demo.crew`: Kenji leads a crew, and Maya is in it. `lead` makes the member the leader of one, `new` lets them start it,
    /// `asked` lets Kenji ask them.
    enum Crew: String { case lead, new, asked, none }

    static var crew: Crew? { isActive ? value("demo.crew").flatMap(Crew.init) : nil }

    /// `-demo.pin 1`: everybody has pinned the first of their games. With 2 or 3 they have pinned so many, and say something about them.
    static var pins: Int { isActive ? value("demo.pin").flatMap(Int.init) ?? 0 : 0 }

    static var gallery: String? { isActive ? value("demo.gallery") : nil }

    private static func value(_ key: String) -> String? { UserDefaults.standard.string(forKey: key) }
}
