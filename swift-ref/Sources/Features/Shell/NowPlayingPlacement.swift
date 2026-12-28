import SwiftUI

// The minimized game sits above the tab bar. iOS 26.1 has a place for it that also
// moves into the bar when it collapses. Before that it is an inset of every tab.

extension View {
    @ViewBuilder
    func nowPlayingAccessory() -> some View {
        #if compiler(>=6.2.1)
        if #available(iOS 26.1, *) { modifier(SystemAccessory()) } else { self }
        #else
        self
        #endif
    }

    @ViewBuilder
    func nowPlayingInset() -> some View {
        #if compiler(>=6.2.1)
        if #available(iOS 26.1, *) { self } else { modifier(CapsuleInset()) }
        #else
        modifier(CapsuleInset())
        #endif
    }

    /// The bar gives its space to the content while scrolling down.
    @ViewBuilder
    func collapsingTabBar() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { tabBarMinimizeBehavior(.onScrollDown) } else { self }
        #else
        self
        #endif
    }
}

#if compiler(>=6.2.1)
@available(iOS 26.1, *)
private struct SystemAccessory: ViewModifier {
    @Environment(PlayCenter.self) private var play

    func body(content: Content) -> some View {
        content.tabViewBottomAccessory(isEnabled: play.stage == .minimized) { NowPlayingBar() }
    }
}
#endif

private struct CapsuleInset: ViewModifier {
    @Environment(PlayCenter.self) private var play

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if play.stage == .minimized {
                NowPlayingBar()
                    .glass(.regular, in: Capsule(), interactive: true)
                    // Across a whole iPad the title and its buttons would be far apart.
                    .frame(maxWidth: 520)
                    .padding(.horizontal, OnvoSpacing.md)
                    .padding(.bottom, OnvoSpacing.sm)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onvoAnimation(value: play.stage)
    }
}
