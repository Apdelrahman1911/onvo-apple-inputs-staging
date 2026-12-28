import Foundation
import Observation
import SwiftUI

/// Whether an AI agent works for this account, for one row of the Create page.
@MainActor
@Observable
final class AgentStatusModel {
    enum Status: Equatable { case none, waiting, connected(Int) }

    private(set) var status = Status.none
    @ObservationIgnored private let api: AgentsAPI

    init(api: AgentsAPI) { self.api = api }

    func load() async {
        // Without an answer the row offers what it said before. The settings tell more.
        guard let connections = try? await api.connections(), !Task.isCancelled else { return }
        status = Self.status(of: connections)
    }

    func clear() { status = .none }

    static func status(of connections: [AgentAccess], at now: Date = Date()) -> Status {
        let count = connections.filter { $0.isConnected(at: now) }.count
        if count > 0 { return .connected(count) }
        return connections.contains { $0.isPending(at: now) } ? .waiting : .none
    }
}

struct AgentStatusRow: View {
    let model: AgentStatusModel
    let onOpen: () -> Void

    var body: some View {
        switch model.status {
        case .none:
            ActionRow(tr("agents.entry.connect"), detail: tr("studio.new.agent.body"), icon: .bot, accessory: .chevron, action: onOpen)
        case .waiting:
            ActionRow(tr("agents.entry.waiting"), detail: tr("agents.entry.waitingText"), icon: .bot, accessory: .chevron, action: onOpen)
        case .connected(let count):
            ActionRow(tr(count == 1 ? "agents.entry.connected" : "agents.entry.connectedMany"), detail: tr("agents.entry.connectedText"),
                      icon: .bot, accessory: .chevron, action: onOpen)
        }
    }
}
