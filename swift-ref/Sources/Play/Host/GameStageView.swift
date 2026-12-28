import SwiftUI
import UIKit

/// Shows the web view of a running game. The view is borrowed: when SwiftUI drops this one,
/// the game goes back to its host and keeps running.
struct GameHostView: UIViewRepresentable {
    let host: GameHost

    func makeUIView(context: Context) -> GameStageView { GameStageView(host: host) }
    func updateUIView(_ view: GameStageView, context: Context) { view.host = host }
}

final class GameStageView: UIView {
    /// A restart for a new release brings a new host into the same view.
    weak var host: GameHost? {
        didSet {
            guard host !== oldValue, window != nil else { return }
            oldValue?.leave(self)
            host?.enter(self)
        }
    }

    init(host: GameHost) {
        self.host = host
        super.init(frame: .zero)
        backgroundColor = .black
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used in a storyboard") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { host?.leave(self) } else { host?.enter(self) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for view in subviews { view.frame = bounds }
    }
}
