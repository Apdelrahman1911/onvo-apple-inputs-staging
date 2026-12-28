import MindwireChatKit
import SwiftUI

/// A finished version inside the chat, with its art and the way to play it. Rows of the transcript
/// live in cells of their own, so everything they need is handed over.
struct BuildVersionCard: View {
    let context: ChatToolContext
    let app: AppModel

    var body: some View {
        if let staged = StagedVersion(context.call.output) {
            card(staged)
        } else {
            let hasFailed = context.call.isError == true
            HStack(spacing: OnvoSpacing.sm) {
                Icon(hasFailed ? .alert : .rocket, size: 18)
                if context.isRunning { ChatShimmerText(tr("build.step.stage")) } else { Text(tr(hasFailed ? "build.version.failed" : "build.step.stage")) }
            }
            .onvoFont(.meta)
            .foregroundStyle(hasFailed ? OnvoColor.danger : OnvoColor.textSecondary)
            .frame(minHeight: 32)
        }
    }

    private func card(_ staged: StagedVersion) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CoverImage(staged.images?.first, title: staged.title, radius: 0) { EmptyView() }
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: staged.title).onvoFont(.title2).foregroundStyle(OnvoColor.text).lineLimit(2)
                    Text(tr("build.version.ready", ["version": staged.version])).onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                }
                EvenRow(spacing: OnvoSpacing.sm) {
                    OnvoButton(tr("build.version.play"), icon: .play, kind: .inverse, fullWidth: true, task: { [app] in
                        await BuildPlay(app: app).play(staged.game, version: staged.version)
                    })
                    OnvoButton(tr("build.version.share"), kind: .secondary, fullWidth: true) { [app] in
                        app.router.open(.project(ProjectTarget(id: staged.game, section: .link)))
                    }
                }
            }
            .padding(OnvoSpacing.lg)
        }
        .background(OnvoColor.card)
        .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
        .frame(maxWidth: 460)
        .padding(.vertical, OnvoSpacing.xs)
        .environment(\.locale, Locale(identifier: L.shared.locale.rawValue))
    }
}
