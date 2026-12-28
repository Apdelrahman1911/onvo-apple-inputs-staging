import SwiftUI
import OnvoPlay

/// What a player can report to ONVO without leaving the game.
enum PlayerReport: Equatable {
    case game(id: String)
    case room(id: String, game: String)
    case player(id: String)
}

extension View {
    /// Asks for the reason, sends the report and says how it went.
    func playerReport(_ report: Binding<PlayerReport?>, session: PlaySession) -> some View {
        modifier(ReportDialog(report: report, session: session))
    }
}

private struct ReportDialog: ViewModifier {
    @Binding var report: PlayerReport?
    let session: PlaySession
    @Environment(AppModel.self) private var model
    @State private var result: Result?

    private enum Result { case sent, failed }
    private static let reasons = ["spam", "harassment", "hate", "nudity", "violence", "other"]

    func body(content: Content) -> some View {
        content
            .confirmationDialog(tr("report.title"), isPresented: Binding(get: { report != nil }, set: { if !$0 { report = nil } }),
                                titleVisibility: .visible, presenting: report) { report in
                // The service only takes reports from accounts. A guest gets the address of the same people.
                if session.hasAccount {
                    ForEach(Self.reasons, id: \.self) { reason in
                        Button(tr("report.reason.\(reason)")) { send(report, reason: reason) }
                    }
                } else {
                    Button(tr("auth.menu.support"), action: SupportMail.write)
                }
                Button(tr("common.cancel"), role: .cancel) {}
            } message: { _ in
                Text(tr(session.hasAccount ? "report.subtitle" : "report.guest.text"))
            }
            .alert(tr(result == .failed ? "report.error" : "report.success"),
                   isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
                Button(tr("common.done")) {}
            }
    }

    private func send(_ report: PlayerReport, reason: String) {
        let api = model.api
        Task {
            do {
                switch report {
                case .game(let id): try await api.games.report(.game, game: id, reason: reason)
                case .room(let id, let game): try await reportRoom(id, of: game, reason: reason, api: api)
                case .player(let id): try await api.reports.submit(targetType: .user, targetId: id, reason: reason)
                }
                Haptics.play(.success)
                result = .sent
            } catch {
                Haptics.play(.failure)
                result = .failed
            }
        }
    }

    /// The service only takes reports about rooms that are open and public. One that just
    /// closed still counts against its game.
    private func reportRoom(_ id: String, of game: String, reason: String, api: OnvoAPI) async throws {
        do {
            try await api.games.report(.room(id), game: game, reason: reason)
        } catch let error as APIError where error.code == .notFound {
            try await api.games.report(.game, game: game, reason: reason)
        }
    }
}
