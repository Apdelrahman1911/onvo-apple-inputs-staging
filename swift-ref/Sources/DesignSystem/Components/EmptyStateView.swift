import SwiftUI

/// A polished, centered empty state: an on-brand vector illustration, a title, an
/// optional message, and an optional action (CTA). Use `ErrorStateView` for the
/// offline / failed-to-load variant with a retry button.
struct EmptyStateView<Action: View>: View {
    let art: EmptyArt
    let title: String
    var message: String?
    @ViewBuilder var action: () -> Action

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            EmptyArtView(art: art)
            VStack(spacing: OnvoSpacing.xs) {
                Text(title).font(.headline).multilineTextAlignment(.center)
                if let message, !message.isEmpty {
                    Text(message).font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            action()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, OnvoSpacing.xl)
        .padding(.vertical, OnvoSpacing.xxl)
    }
}

extension EmptyStateView where Action == EmptyView {
    init(art: EmptyArt, title: String, message: String? = nil) {
        self.art = art
        self.title = title
        self.message = message
        self.action = { EmptyView() }
    }
}

/// The offline / failed-to-load state — distinct art + a Try-again button, so a
/// network error never masquerades as "nothing here".
struct ErrorStateView: View {
    var retry: () -> Void
    var body: some View {
        EmptyStateView(art: .offline, title: tr("error.title"), message: tr("error.hint")) {
            Button(tr("common.retry"), action: retry)
                .buttonStyle(.glass)
        }
    }
}
