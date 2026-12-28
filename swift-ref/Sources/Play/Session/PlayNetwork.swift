import Foundation
import Network

/// The way to the internet, as far as games care: when it changes, and whether it is free
/// to use for downloads nobody asked for.
@MainActor
final class PlayNetwork {
    /// A usable path appeared or moved, for example from Wi-Fi to cellular.
    var onChange: () -> Void = {}
    private var isUnmetered = false
    /// Nobody asked for these downloads, so they cost neither data nor the last of the battery.
    var allowsPrefetch: Bool { isUnmetered && !ProcessInfo.processInfo.isLowPowerModeEnabled }

    private let monitor = NWPathMonitor()
    private var current: Route?

    /// The parts of a path that decide whether open connections survive.
    private struct Route: Equatable {
        let isUsable: Bool
        let interfaces: [String]
    }

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in self?.follow(path) }
        }
        monitor.start(queue: DispatchQueue(label: "me.onvo.play.network"))
    }

    deinit { monitor.cancel() }

    private func follow(_ path: NWPath) {
        let route = Route(isUsable: path.status == .satisfied, interfaces: path.availableInterfaces.map(\.name))
        isUnmetered = route.isUsable && !path.isExpensive && !path.isConstrained
        defer { current = route }
        guard let current, current != route, route.isUsable else { return }
        onChange()
    }
}
