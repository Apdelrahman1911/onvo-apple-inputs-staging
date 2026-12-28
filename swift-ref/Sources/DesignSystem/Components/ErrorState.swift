import SwiftUI

/// Shown when a page could not load and there is nothing cached to show instead.
///
///     case .failed(let error): ErrorState(error) { Task { await model.load() } }
struct ErrorState: View {
    private let error: Error?
    private let message: String?
    private let retry: (() -> Void)?

    /// Without `retry`, or when trying again can not help, there is no button.
    init(_ error: Error, retry: (() -> Void)? = nil) {
        self.error = error
        message = nil
        self.retry = retry
    }

    /// - Parameter message: nil describes a connection problem.
    init(message: String?, retry: (() -> Void)? = nil) {
        error = nil
        self.message = message
        self.retry = retry
    }

    var body: some View {
        let text = failure
        EmptyState(art: text.art, title: text.title, message: text.message) {
            if let retry, text.canRetry {
                OnvoButton(tr("common.retry"), icon: .refresh, kind: .secondary, action: retry)
            }
        }
    }

    private var failure: FailureText {
        let isOnline = NetworkStatus.shared.isOnline
        if let error { return FailureText(error, isOnline: isOnline) }
        if let message { return FailureText(.other, detail: message) }
        return FailureText(isOnline ? .unreachable : .offline)
    }
}

/// The small form for the end of a list, when the first pages are already there.
struct InlineErrorState: View {
    let error: Error
    let retry: () -> Void

    var body: some View {
        let text = FailureText(error, isOnline: NetworkStatus.shared.isOnline)
        HStack(spacing: OnvoSpacing.md) {
            Text(text.short)
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            OnvoButton(tr("common.retry"), kind: .secondary, size: .small, action: retry)
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.md)
    }
}
