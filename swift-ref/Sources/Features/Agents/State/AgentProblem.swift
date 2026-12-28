import Foundation

/// Why something with agents did not work.
enum AgentProblem: Equatable, Sendable {
    case offline, network, unavailable, denied, limited
    /// All connections are in use, links that wait included.
    case full
    /// The link that was to be replaced has been used, or allows something else.
    case changed

    init(_ error: any Error, replacing: Bool = false, isOnline: Bool = true) {
        guard let error = error as? APIError else { self = .network; return }
        switch error.httpStatus {
        case 404: self = .unavailable
        case 401, 403: self = .denied
        case 409: self = replacing ? .changed : .full
        case 429: self = .limited
        default: self = error.isOffline && !isOnline ? .offline : .network
        }
    }

    var textKey: String {
        switch self {
        case .offline: "agents.offline"
        case .network: "agents.error.network"
        case .unavailable: "agents.error.unavailable"
        case .denied: "agents.error.denied"
        case .limited: "agents.error.limited"
        case .full: "agents.error.full"
        case .changed: "agents.connect.changed"
        }
    }
}
