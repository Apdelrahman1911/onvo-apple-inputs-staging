import Accessibility
import UIKit

/// Messages for people who do not see them, or need longer to reach their button.
@MainActor
enum ToastSpeech {
    /// Finding a button takes longer with VoiceOver and Switch Control.
    static var needsTime: Bool {
        UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
    }

    static func announce(_ toast: Toast) {
        var words = AttributedString([toast.title, toast.detail, toast.action?.title].compactMap { $0 }.joined(separator: ". "))
        words.accessibilitySpeechAnnouncementPriority = toast.style == .error ? .high : .default
        AccessibilityNotification.Announcement(words).post()
    }
}
