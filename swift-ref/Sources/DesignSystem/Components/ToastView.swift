import SwiftUI

/// The content of the toast window: the current message below the status bar.
struct ToastHost: View {
    let center: ToastCenter
    /// Reports where the message is, so touches elsewhere reach the app.
    let onMove: (CGRect) -> Void
    /// The window opens together with the first message. Waiting for one empty pass lets it slide in.
    @State private var isReady = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.allowsHitTesting(false)
            if isReady, let toast = center.current {
                ToastView(toast: toast, center: center) { frame in
                    // The message on its way out still moves, but only the new one counts.
                    if center.current?.id == toast.id { onMove(frame) }
                }
                .id(toast.id)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .onvoAnimation(OnvoMotion.layout, value: isReady ? center.current?.id : nil)
        .onAppear { isReady = true }
        // The window is outside the app's view tree, so it brings the language itself.
        .environment(\.layoutDirection, L.shared.locale.layoutDirection)
        .environment(\.locale, Locale(identifier: L.shared.locale.rawValue))
    }
}

private struct FrameReader: View {
    let onChange: (CGRect) -> Void

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            Color.clear
                .onAppear { onChange(frame) }
                .onChange(of: frame) { _, frame in onChange(frame) }
        }
    }
}

struct ToastView: View {
    let toast: Toast
    let center: ToastCenter
    var onMove: (CGRect) -> Void = { _ in }
    @State private var drag: CGFloat = 0
    @GestureState private var isHeld = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        HStack(spacing: 10) {
            mark
            layout {
                texts
                if let action = toast.action { button(action) }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, toast.action == nil || isStacked ? 18 : 7)
        .padding(.vertical, isStacked ? 14 : 7)
        .frame(minHeight: 48)
        .glass(.regular, in: RoundedRectangle.onvo(OnvoRadius.card), interactive: true)
        // Only the glass itself takes touches. The bar buttons next to it stay usable.
        .background { FrameReader(onChange: onMove) }
        .frame(maxWidth: 460)
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, OnvoSpacing.xs)
        .offset(y: drag)
        .gesture(swipe)
        // Also covers a drag the system takes over, such as pulling down Notification Center.
        .onChange(of: isHeld) { _, isHeld in
            if isHeld { hold() } else { letGo() }
        }
        .accessibilityAction(.escape) { center.dismiss(toast.id) }
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(toast.title)
                .onvoFont(.label)
                .foregroundStyle(OnvoColor.text)
                .lineLimit(isStacked ? 4 : 2)
            if let detail = toast.detail {
                Text(detail)
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .lineLimit(isStacked ? 3 : 1)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// Large text and a button do not fit next to each other.
    private var isStacked: Bool { typeSize.isAccessibilitySize }

    @ViewBuilder
    private var mark: some View {
        if let icon = toast.icon ?? defaultIcon {
            Icon(icon, filled: true, size: 22)
                .foregroundStyle(toast.style == .error ? OnvoColor.danger : OnvoColor.text)
                .accessibilityHidden(true)
        }
    }

    private var defaultIcon: OnvoIcon? {
        switch toast.style {
        case .error: .alert
        case .success: .checkCircle
        case .info: nil
        }
    }

    /// Solid, because glass does not go on glass.
    private func button(_ action: Toast.Action) -> some View {
        OnvoButton(action.title, kind: .inverse, size: .small) {
            center.dismiss(toast.id)
            action.perform()
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($isHeld) { _, isHeld, _ in isHeld = true }
            .onChanged { value in
                // It follows the finger up and only gives a little on the way down.
                let distance = value.translation.height
                drag = distance < 0 ? distance : distance / 6
            }
            .onEnded { value in
                if value.predictedEndTranslation.height < -36 { center.dismiss(toast.id) }
            }
    }

    private func hold() {
        guard center.current?.id == toast.id else { return }
        center.hold()
    }

    private func letGo() {
        guard center.current?.id == toast.id else { return }
        withOnvoAnimation(OnvoMotion.control) { drag = 0 }
        center.release()
    }
}
