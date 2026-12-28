import SwiftUI

extension View {
    /// Keeps a page's main action within reach of the thumb. The content scrolls underneath
    /// and ends above the bar.
    ///
    ///     ScrollView { … }
    ///         .bottomActionBar { OnvoButton(tr("game.play"), kind: .glassAction, size: .large, fullWidth: true) { … } }
    ///
    /// The bar has no surface of its own: the buttons float, and the content fades behind
    /// them. Use the glass button kinds here, and solid kinds inside sheets.
    func bottomActionBar<Bar: View>(isVisible: Bool = true, @ViewBuilder content: () -> Bar) -> some View {
        modifier(BottomActionBar(isVisible: isVisible, bar: content()))
    }
}

private struct BottomActionBar<Bar: View>: ViewModifier {
    let isVisible: Bool
    let bar: Bar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            // The system blurs and fades the scrolling content behind a safe area bar.
            content
                .safeAreaBar(edge: .bottom, spacing: 0) { slot { floating } }
                .onvoAnimation(value: isVisible)
        } else {
            inset(content)
        }
        #else
        inset(content)
        #endif
    }

    private func inset(_ content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) { slot { floating.background { ScrollFade() } } }
            .onvoAnimation(value: isVisible)
    }

    @ViewBuilder
    private func slot(@ViewBuilder _ bar: () -> some View) -> some View {
        if isVisible {
            bar().transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// Large text needs the whole width for every button.
    private var layout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: OnvoSpacing.sm)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
    }

    private var floating: some View {
        GlassContainer {
            layout { bar }
        }
        .frame(maxWidth: OnvoSize.readable)
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.md)
        .frame(maxWidth: .infinity)
    }
}

/// The older systems' stand-in for the scroll edge effect: a material that starts clear.
private struct ScrollFade: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceTransparency {
                OnvoColor.canvas.overlay(alignment: .top) { Hairline() }
            } else {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(OnvoColor.canvas.opacity(0.5))
                    .mask {
                        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.4)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
    }
}
