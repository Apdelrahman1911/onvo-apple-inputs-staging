import SwiftUI

/// `m:ss` until a moment. VoiceOver hears it when it matters and not every second.
struct CountdownText: View {
    let deadline: Date
    /// The last seconds a release gives, however far away its time is.
    var limit: Int = .max
    /// Seconds alone, for the short countdowns that are part of a sentence.
    var format: (Int) -> String = Countdown.text

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = min(limit, Countdown.seconds(until: deadline, now: context.date))
            Text(verbatim: format(seconds))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .accessibilityLabel(PlayerText.timeLeft(seconds))
                .onChange(of: seconds) { _, left in
                    guard Countdown.isSpoken(left) else { return }
                    AccessibilityNotification.Announcement(PlayerText.timeLeft(left)).post()
                }
        }
    }
}
