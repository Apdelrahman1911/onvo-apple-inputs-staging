import SwiftUI
import UIKit

extension View {
    /// Turns the screen up while a code is held in front of a camera. Leaving the view or the
    /// app gives the person their own brightness back.
    func brightScreen(_ isOn: Bool) -> some View { modifier(BrightScreen(isOn: isOn)) }
}

private struct BrightScreen: ViewModifier {
    let isOn: Bool
    @State private var before: CGFloat?
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: isOn && scenePhase == .active, initial: true) { _, isBright in
                if isBright { raise() } else { restore() }
            }
            .onDisappear(perform: restore)
    }

    private var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }

    private func raise() {
        guard before == nil, let screen, screen.brightness < 0.9 else { return }
        before = screen.brightness
        screen.brightness = 1
    }

    private func restore() {
        guard let value = before else { return }
        before = nil
        screen?.brightness = value
    }
}
