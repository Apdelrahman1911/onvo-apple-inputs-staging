import SwiftUI

/// Tells the playback everything that holds the picture, except for the button and the game card,
/// which report by themselves.
struct StoryPauses: ViewModifier {
    let playback: StoryPlayback
    let hasSheet: Bool
    let asks: Bool
    let isWriting: Bool
    let isHeld: Bool
    let isDragged: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

    func body(content: Content) -> some View {
        content
            .onChange(of: phase, initial: true) { _, phase in playback.set(.inactive, phase != .active) }
            .onChange(of: isVoiceOverOn, initial: true) { _, isOn in playback.set(.voiceOver, isOn) }
            .onChange(of: hasSheet, initial: true) { _, isOpen in playback.set(.sheet, isOpen) }
            .onChange(of: asks) { _, asks in playback.set(.alert, asks) }
            .onChange(of: isWriting) { _, isWriting in playback.set(.writing, isWriting) }
            .onChange(of: isHeld) { _, isHeld in playback.set(.hold, isHeld) }
            .onChange(of: isDragged) { _, isDragged in playback.set(.drag, isDragged) }
    }
}

/// Arrows, space and Escape of a keyboard.
struct StoryKeys: ViewModifier {
    let playback: StoryPlayback
    let isOn: Bool
    let close: () -> Void
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        content.background {
            if isOn {
                Group {
                    key(.leftArrow) { direction == .leftToRight ? playback.back() : playback.next() }
                    key(.rightArrow) { direction == .leftToRight ? playback.next() : playback.back() }
                    key(.space) { playback.set(.button, !playback.pauses.contains(.button)) }
                    key(.escape, close)
                }
                .opacity(0)
                .accessibilityHidden(true)
            }
        }
    }

    private func key(_ key: KeyEquivalent, _ action: @escaping () -> Void) -> some View {
        Button("", action: action).keyboardShortcut(key, modifiers: [])
    }
}

/// The way through the stories for a pointer, next to the card.
struct StoryArrows: View {
    let playback: StoryPlayback
    let width: CGFloat

    var body: some View {
        HStack(spacing: width + OnvoSpacing.xxl) {
            // The stack and the chevrons turn around in Arabic by themselves.
            IconButton(.chevronLeft, label: tr("stories.prev"), surface: .clearGlass, size: 48, action: playback.back)
            IconButton(.chevronRight, label: tr("stories.next"), surface: .clearGlass, size: 48, action: playback.next)
        }
        .fixedSize()
    }
}
