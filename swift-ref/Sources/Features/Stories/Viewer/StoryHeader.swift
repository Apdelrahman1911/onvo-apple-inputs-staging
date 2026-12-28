import SwiftUI

/// The bars, who shared the story and when, and the two buttons that hold it.
struct StoryHeader: View {
    let story: Story
    let playback: StoryPlayback
    let isOwn: Bool
    let isOver: Bool
    let actions: StoryActions

    var body: some View {
        VStack(spacing: 6) {
            StoryProgress(story: story.id, playback: playback)
            HStack(spacing: 0) {
                Button(action: actions.profile) { author }
                    .buttonStyle(.pressable)
                    .accessibilityHint(tr("stories.viewer.profile"))
                Spacer(minLength: OnvoSpacing.xs)
                let isPaused = playback.pauses.contains(.button)
                IconButton(isPaused ? .play : .pause, label: tr(isPaused ? "stories.viewer.play" : "stories.viewer.pause"), size: 40) {
                    playback.set(.button, !isPaused)
                }
                IconButton(.more, label: tr("stories.viewer.options"), size: 40) { actions.open(.menu(story)) }
            }
        }
        .padding(.top, OnvoSpacing.md)
        .padding(.leading, OnvoSpacing.lg)
        .padding(.trailing, OnvoSpacing.sm)
        // Larger names would push the buttons out of the picture.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var author: some View {
        HStack(spacing: 10) {
            Avatar(url: story.user.avatarUrl, name: story.user.name, size: 34)
            HStack(spacing: 6) {
                MemberName(isOwn ? tr("stories.your") : story.user.name, badges: isOwn ? [] : story.user.badgeMarks, style: .label)
                if let created {
                    Text(verbatim: "· " + OnvoFormat.relative(created))
                        .onvoFont(.meta)
                        .foregroundStyle(.white.opacity(0.76))
                        .fixedSize()
                        .layoutPriority(1)
                }
            }
            .shadow(color: .black.opacity(0.4), radius: 4)
        }
        .foregroundStyle(.white)
        .frame(minHeight: OnvoSize.touch)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(story.user.name)
        .accessibilityValue(created.map { OnvoFormat.spoken($0) } ?? "")
    }

    private var created: Date? { RelativeTime.date(from: story.createdAt) }
}

/// One bar for each story of this person. They fill in the direction of reading.
private struct StoryProgress: View {
    let story: String
    let playback: StoryPlayback

    var body: some View {
        let series = playback.series(of: story)
        // Somebody whose turn is still to come has not begun.
        let isOn = series.contains(playback.current)
        let place = series.firstIndex(of: isOn ? playback.current : story)
        HStack(spacing: 4) {
            ForEach(Array(series.enumerated()), id: \.element) { index, _ in
                if index == place, isOn {
                    TimelineView(.animation(paused: !playback.run.isOn)) { _ in bar(playback.progress) }
                } else {
                    bar(index < place ?? 0 ? 1 : 0)
                }
            }
        }
        .frame(height: 3)
        .padding(.trailing, OnvoSpacing.sm)
        .accessibilityHidden(true)
    }

    private func bar(_ value: Double) -> some View {
        GeometryReader { proxy in
            Capsule()
                .fill(.white.opacity(0.33))
                .overlay(alignment: .leading) {
                    Capsule().fill(.white).frame(width: value > 0 ? max(3, proxy.size.width * value) : 0)
                }
        }
    }
}
