import SwiftUI

/// The play link as a code for the phone of a friend.
struct ProjectCodeSheet: View {
    let model: ProjectModel
    @State private var code: UIImage?

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            SheetHeader(tr("studio.link.title"))
            if let project = model.project, let link = project.link {
                let url = GamePlayAddress.url(link.id)
                Group {
                    if let code {
                        Image(uiImage: code).resizable().interpolation(.high).scaledToFit()
                    } else {
                        SkeletonBox().aspectRatio(1, contentMode: .fit).skeleton()
                    }
                }
                .frame(maxWidth: 300)
                .background(Color.white)
                .onvoCorners(OnvoRadius.xl)
                .artEdge(OnvoRadius.xl)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(tr("studio.link.qr.note", ["title": StudioText.title(project)]))
                .task(id: url) { code = QRCode.image(for: url) }
                Text(tr("studio.link.qr.note", ["title": StudioText.title(project)]))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, OnvoSpacing.xl)
                    .accessibilityHidden(true)
                CopyLinkButton(url: url, title: tr("studio.link.copy"), done: tr("studio.link.copied"), kind: .secondary, size: .large, fullWidth: true)
                    .padding(.horizontal, OnvoSpacing.page)
            }
        }
        .padding(.bottom, OnvoSpacing.lg)
        .fittedSheet()
        .brightScreen(true)
    }
}
