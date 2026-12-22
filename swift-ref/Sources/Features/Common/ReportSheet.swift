import SwiftUI

/// Abuse report sheet — reason radio list + optional note, submitted to
/// `reports`. Reused for posts, messages, users, and stories.
struct ReportSheet: View {
    let targetType: ReportsAPI.Target
    let targetId: String

    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    @State private var reason: String = "spam"
    @State private var note: String = ""
    @State private var submitting = false

    private let reasons: [(key: String, labelKey: String)] = [
        ("spam", "report.reason.spam"),
        ("harassment", "report.reason.harassment"),
        ("hate", "report.reason.hate"),
        ("nudity", "report.reason.nudity"),
        ("violence", "report.reason.violence"),
        ("other", "report.reason.other"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(reasons, id: \.key) { item in
                        Button { reason = item.key } label: {
                            HStack {
                                Text(tr(item.labelKey)).foregroundStyle(.primary)
                                Spacer()
                                if reason == item.key {
                                    Image(systemName: "checkmark").foregroundStyle(OnvoColor.brand)
                                }
                            }
                        }
                    }
                } header: {
                    Text(tr("report.subtitle"))
                }
                Section {
                    TextField(tr("report.notePlaceholder"), text: $note, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle(tr("report.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("report.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(submitting ? tr("report.submitting") : tr("report.submit"), action: submit)
                        .disabled(submitting)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func submit() {
        submitting = true
        Task {
            do {
                try await model.api.reports.submit(targetType: targetType, targetId: targetId,
                                                    reason: reason, note: note.isEmpty ? nil : note)
                toasts.success(tr("report.success"))
                dismiss()
            } catch {
                toasts.error(tr("report.error"))
            }
            submitting = false
        }
    }
}
