import SwiftUI

/// What the review asks for. Each line opens the place where it is repaired.
struct ReviewIssues: View {
    let review: GameReview
    let repair: (GameReview.Issue) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let note = review.note, !note.isEmpty {
                Text(verbatim: note).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            } else if review.issues.isEmpty {
                Text(tr("studio.issue.unknown")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            }
            ForEach(review.issues) { issue in
                Button { repair(issue) } label: {
                    HStack(spacing: OnvoSpacing.md) {
                        Icon(.alert, size: 20).foregroundStyle(OnvoColor.danger)
                        Text(StudioText.issue(issue))
                            .onvoFont(.callout)
                            .foregroundStyle(OnvoColor.text)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
                    }
                    .padding(.vertical, 10)
                    .frame(minHeight: OnvoSize.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
