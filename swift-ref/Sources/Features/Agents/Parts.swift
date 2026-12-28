import SwiftUI
import UniformTypeIdentifiers

/// Handing text to an agent.
@MainActor
enum AgentClipboard {
    private static var copied: (id: String, change: Int)?

    /// The ticket leaves the pasteboard when the link ends. It is not kept on this device only:
    /// copying here and pasting on a Mac is what most people do.
    static func copy(_ message: AgentMessage) {
        let board = UIPasteboard.general
        board.setItems([[UTType.utf8PlainText.identifier: message.text]], options: [.expirationDate: message.until])
        copied = (message.link, board.changeCount)
        Haptics.play(.success)
    }

    /// Never inspect the pasteboard or clear something copied since our request.
    static func clear(_ id: String? = nil) {
        guard let last = copied, id == nil || id == last.id else { return }
        copied = nil
        let board = UIPasteboard.general
        if board.changeCount == last.change { board.items = [] }
    }
}

/// Words for connections.
@MainActor
enum AgentText {

    static func title(_ title: AgentSummary.Title) -> String {
        switch title {
        case .agent: tr("agents.row.agent")
        case .waiting: tr("agents.row.waiting")
        case .unused: tr("agents.row.unused")
        case .name(let name): name.isEmpty ? tr("agents.row.agent") : name
        }
    }

    static func access(_ access: AgentSummary.Access, games: AgentGames) -> String {
        switch access {
        case .full: tr("agents.access.fullShort")
        case .game(let id): games.title(id)
        case .read: tr("agents.access.read")
        case .limited: tr("agents.access.limited")
        }
    }

    static func activity(_ activity: AgentSummary.Activity) -> String {
        switch activity {
        case .linkExpires(let date): tr("agents.row.linkExpires", ["date": OnvoFormat.time(date)])
        case .disconnected: tr("agents.row.disconnected")
        case .justNow: tr("agents.row.justNow")
        case .lastUsed(let date): tr("agents.row.lastUsed", ["when": OnvoFormat.spoken(date)])
        case .created(let date): tr("agents.detail.created") + " " + OnvoFormat.date(date)
        case .connected: tr("agents.row.connected")
        }
    }

    static func group(_ category: String) -> String {
        let known: Set = ["games", "deployments", "data", "rooms", "library", "profile", "posts", "stories", "inbox", "notifications"]
        return tr("agents.group." + (known.contains(category) ? category : "other"))
    }

    static func dateTime(_ date: Date) -> String { OnvoFormat.dateTime(date) }

    static func problem(_ error: any Error, replacing: Bool = false) -> AgentProblem? {
        guard APIError.shown(error) != nil else { return nil }
        return AgentProblem(error, replacing: replacing, isOnline: NetworkStatus.shared.isOnline)
    }
}

/// How long the access lasts, as a row with a menu.
struct LifeRow: View {
    let title: String
    @Binding var life: AgentLife

    var body: some View {
        Menu {
            Picker(title, selection: $life) {
                ForEach(AgentLife.allCases, id: \.self) { Text(tr("agents.duration.\($0.rawValue)")).tag($0) }
            }
        } label: {
            OnvoRow(title, icon: .clock, value: tr("agents.duration.\(life.rawValue)"), accessory: .chevron)
        }
        .buttonStyle(.row)
    }
}

/// Chooses one of the own projects.
struct ProjectRow: View {
    let title: String
    @Binding var game: String?
    let games: AgentGames

    var body: some View {
        switch games.projects {
        case _ where games.projects.value?.isEmpty == false:
            Menu {
                Picker(title, selection: $game) {
                    ForEach(games.projects.value ?? []) { Text(verbatim: games.title($0.id)).tag(String?.some($0.id)) }
                }
            } label: {
                OnvoRow(title, icon: .games, value: game.map(games.title) ?? tr("agents.access.chooseGame"), accessory: .chevron)
            }
            .buttonStyle(.row)
        case _ where games.projects.value != nil:
            Hint(tr("agents.access.newGameHint"), icon: .info).padding(OnvoSpacing.lg)
        case _ where games.projects.error != nil:
            ActionRow(tr("agents.limits.gamesError"), detail: tr("dm.retry"), icon: .refresh) { Task { await games.load() } }
        default:
            OnvoRow(title, icon: .games, accessory: .loading)
        }
    }
}
