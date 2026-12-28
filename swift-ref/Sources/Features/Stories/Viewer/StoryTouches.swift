import SwiftUI

enum StoryTouch {
    /// How far from the left, from 0 to 1.
    case tapped(CGFloat)
    case swiped(toLeft: Bool)
    case down, up
}

/// Taps, a held finger and swipes on the card.
///
/// Both gestures keep their state in `GestureState`. The system takes a finger away without a
/// word when it closes the viewer itself, and only this state ends with it.
struct StoryTouches: ViewModifier {
    let isOn: Bool
    let isWriting: Bool
    @Binding var drag: CGSize
    @Binding var isHeld: Bool
    let perform: (StoryTouch) -> Void

    @GestureState private var isSwiping = false
    @State private var axis: Axis?

    func body(content: Content) -> some View {
        content
            .environment(\.storyTouch, StoryTouchHandler(isOn: isOn, setHeld: { isHeld = $0 && !isSwiping && !isWriting }, perform: perform))
            .simultaneousGesture(swipe, including: isOn && !isWriting ? .all : .subviews)
            .onChange(of: isSwiping) { _, isSwiping in
                if !isSwiping { settle() }
            }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .updating($isSwiping) { _, isSwiping, _ in isSwiping = true }
            .onChanged { value in
                let way = value.translation
                let axis = axis ?? (abs(way.width) > abs(way.height) ? .horizontal : .vertical)
                self.axis = axis
                switch axis {
                case .horizontal: drag = CGSize(width: way.width, height: 0)
                case .vertical: drag = CGSize(width: 0, height: way.height)
                }
            }
            .onEnded { value in
                let way = value.translation, end = value.predictedEndTranslation
                switch axis {
                case .horizontal where abs(way.width) > 70 || abs(end.width) > 220:
                    perform(.swiped(toLeft: way.width < 0))
                case .vertical where way.height > 120 || end.height > 480: perform(.down)
                case .vertical where way.height < -70 || end.height < -320: perform(.up)
                default: break
                }
                axis = nil
            }
    }

    /// A pull that closes and a cube that turns on keep their place. Everything else springs back.
    private func settle() {
        axis = nil
        guard isOn, drag != .zero, drag.height < 1000 else { return }
        withOnvoAnimation(OnvoMotion.control) { drag = .zero }
    }
}

/// Reaches the picture, which lies under the buttons and takes what they leave.
struct StoryTouchHandler {
    var isOn = false
    var setHeld: (Bool) -> Void = { _ in }
    var perform: (StoryTouch) -> Void = { _ in }
}

private struct StoryTouchKey: EnvironmentKey {
    static let defaultValue = StoryTouchHandler()
}

extension EnvironmentValues {
    var storyTouch: StoryTouchHandler {
        get { self[StoryTouchKey.self] }
        set { self[StoryTouchKey.self] = newValue }
    }
}

/// Tells a tap from a held finger.
struct StoryTapArea: View {
    @Environment(\.storyTouch) private var touch
    @GestureState private var isDown = false
    @State private var wasHeld = false
    @State private var width: CGFloat = 1

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max(1, $0) }
            .gesture(press, including: touch.isOn ? .all : .none)
            .task(id: isDown) {
                guard isDown else { return touch.setHeld(false) }
                wasHeld = false
                guard (try? await Task.sleep(for: .milliseconds(220))) != nil else { return }
                wasHeld = true
                touch.setHeld(true)
            }
    }

    private var press: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isDown) { _, isDown, _ in isDown = true }
            .onEnded { value in
                guard !wasHeld, abs(value.translation.width) < 10, abs(value.translation.height) < 10 else { return }
                touch.perform(.tapped(value.location.x / width))
            }
    }
}
