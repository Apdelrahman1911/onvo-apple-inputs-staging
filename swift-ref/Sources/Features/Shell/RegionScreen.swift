import SwiftUI

/// Takes the place of the whole app where the server refuses it. Coming back to the app asks
/// again, so somebody who has traveled on does not have to do anything.
struct RegionScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                EmptyState(art: .locked, title: tr("games.region.title"), message: tr("games.region.body")) {
                    VStack(spacing: OnvoSpacing.sm) {
                        OnvoButton(tr("common.retry"), icon: .refresh, task: check)
                        OnvoButton(tr("auth.menu.support"), kind: .plain) { SupportMail.write() }
                    }
                }
                .frame(maxWidth: OnvoSize.readable)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
    }

    private func check() async {
        guard let problem = await model.checkRegion() else { return }
        if problem.httpStatus == 451 { model.toasts.info(tr("shell.region.still")) } else { model.toasts.failure(problem) }
    }
}

#if DEBUG
#Preview("Region") { RegionScreen().previewsApp() }
#endif
