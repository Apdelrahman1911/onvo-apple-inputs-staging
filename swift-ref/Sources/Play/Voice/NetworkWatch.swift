import Network

/// Tells voice when the network goes and returns, so that a failed connection starts again.
@MainActor
final class NetworkWatch {
    var onChange: ((Bool) -> Void)?
    private var monitor: NWPathMonitor?

    func setActive(_ active: Bool) {
        guard active != (monitor != nil) else { return }
        guard active else {
            monitor?.cancel()
            monitor = nil
            return
        }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            MainActor.assumeIsolated { self?.onChange?(isOnline) }
        }
        monitor.start(queue: .main)
        self.monitor = monitor
    }

    deinit { monitor?.cancel() }
}
