import Foundation
import Observation

/// A short message that slides in at the top and leaves by itself.
struct Toast: Identifiable {
    enum Style: Equatable { case error, success, info }

    struct Action {
        let title: String
        let perform: @MainActor () -> Void
    }

    var id = UUID()
    let title: String
    var detail: String?
    var icon: OnvoIcon?
    var style: Style = .info
    var action: Action?

    fileprivate func says(theSameAs other: Toast) -> Bool {
        title == other.title && detail == other.detail && style == other.style
    }
}

/// Shows messages above everything in the app, sheets and full-screen covers included.
///
///     toasts.success(tr("post.deleted"), action: Toast.Action(title: tr("common.undo")) { … })
///     catch { toasts.failure(error) }
///
/// Views read it from the environment. Models use `ToastCenter.shared`, the same instance.
@MainActor @Observable
final class ToastCenter {
    static let shared = ToastCenter()

    typealias Style = Toast.Style

    private(set) var current: Toast?

    /// Starts watching the connection, so the first failure already knows about it.
    init() { _ = NetworkStatus.shared }

    @ObservationIgnored private var waiting: [Toast] = []
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var shownAt = ContinuousClock.now
    @ObservationIgnored private var isHeld = false
    @ObservationIgnored private lazy var presenter = ToastPresenter(center: self)

    func error(_ message: String) { show(message, style: .error) }
    func success(_ message: String, action: Toast.Action? = nil) { show(message, style: .success, action: action) }
    func info(_ message: String, action: Toast.Action? = nil) { show(message, style: .info, action: action) }

    /// A failed request in words that fit the reason. A cancelled one is not worth a message.
    func failure(_ error: Error) {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
        let text = FailureText(error, isOnline: NetworkStatus.shared.isOnline)
        show(Toast(title: text.short, icon: text.kind == .offline ? .offline : nil, style: .error))
    }

    func show(_ message: String, style: Style = .info, action: Toast.Action? = nil) {
        show(Toast(title: message, style: style, action: action))
    }

    func show(_ toast: Toast) {
        guard !toast.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let current else { return present(toast) }
        if toast.says(theSameAs: current) {
            // Five failed likes are one message that stays a little longer. The new one takes
            // the old one's place, so an Undo always belongs to the last change.
            var next = toast
            next.id = current.id
            present(next, quietly: true)
        } else {
            waiting.removeAll { $0.says(theSameAs: toast) }
            waiting.append(toast)
            // After a burst only the latest news is still worth reading.
            waiting = waiting.suffix(3)
            // News waits behind the current message, but not for long.
            schedule(after: max(.zero, Self.shortestStay(of: current) - (ContinuousClock.now - shownAt)))
        }
    }

    /// Ends the current message, or a certain one if it is still there.
    func dismiss(_ id: Toast.ID? = nil) {
        if let id, id != current?.id { return }
        advance()
    }

    /// A message does not leave while a finger is on it.
    func hold() {
        isHeld = true
        timer?.cancel()
    }

    func release() {
        isHeld = false
        guard let current else { return }
        schedule(after: waiting.isEmpty ? Self.stay(of: current) : Self.shortestStay(of: current))
    }

    // MARK: Queue

    private func present(_ toast: Toast, quietly: Bool = false) {
        // The finger was on the message before this one.
        if !quietly { isHeld = false }
        current = toast
        shownAt = .now
        presenter.show()
        schedule(after: waiting.isEmpty ? Self.stay(of: toast) : Self.shortestStay(of: toast))
        guard !quietly else { return }
        // Successes stay silent: the screen that did the work gives its own feedback.
        if toast.style == .error { Haptics.play(.failure) }
        ToastSpeech.announce(toast)
    }

    private func advance() {
        timer?.cancel()
        if waiting.isEmpty {
            current = nil
            presenter.hide()
        } else {
            present(waiting.removeFirst())
        }
    }

    private func schedule(after delay: Duration) {
        timer?.cancel()
        guard !isHeld else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.advance()
        }
    }

    /// Long enough to read, and to reach the button when there is one.
    private static func stay(of toast: Toast) -> Duration {
        let length = toast.title.count + (toast.detail?.count ?? 0)
        let reading = min(max(2.6, 1.4 + Double(length) * 0.05), 7)
        guard toast.action != nil else { return .seconds(reading) }
        return .seconds(ToastSpeech.needsTime ? 15 : max(reading, 5))
    }

    /// How long a message stays when others wait. An Undo must still be possible to hit.
    private static func shortestStay(of toast: Toast) -> Duration {
        guard toast.action != nil else { return .seconds(1.8) }
        return ToastSpeech.needsTime ? stay(of: toast) : .seconds(4)
    }
}
