import SwiftUI
import CoreImage.CIFilterBuiltins
import UIKit

/// "Your onvo link" — shareable profile link + QR code, copy/share, and a
/// self-test question. Mirrors the web `id` page.
struct OnvoLinkView: View {
    @Environment(AppModel.self) private var model
    @State private var copied = false
    @State private var testSent = false

    private var username: String { model.status?.user.username ?? "" }
    private var link: String { "\(OnvoConfig.webBaseURL.absoluteString)/\(username)" }

    var body: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.lg) {
                Text(tr("id.description")).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if let qr = qrImage(link) {
                    Image(uiImage: qr).interpolation(.none).resizable().scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(OnvoSpacing.md)
                        .background(.white, in: RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous))
                }

                Text(link.replacingOccurrences(of: "https://", with: ""))
                    .font(.callout.weight(.semibold)).foregroundStyle(OnvoColor.brand)

                HStack(spacing: OnvoSpacing.md) {
                    Button { UIPasteboard.general.string = link; copied = true } label: {
                        Label(copied ? tr("id.copied") : tr("id.copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(.glass)
                    if let url = URL(string: link) {
                        ShareLink(item: url) { Label(tr("id.share"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                            .buttonStyle(.glass)
                    }
                }

                Button {
                    testSent = true
                    Task { _ = try? await model.api.messages.send(recipient: username, body: "👋 Test question from your own onvo link!", isAnonymous: true) }
                } label: {
                    Label(testSent ? tr("id.testSent") : tr("id.testSend"), systemImage: "paperplane")
                }
                .disabled(testSent || username.isEmpty)
                .padding(.top, OnvoSpacing.sm)

                Spacer()
            }
            .padding(OnvoSpacing.lg)
        }
        .navigationTitle(tr("id.title"))
        .navigationBarTitleDisplayMode(.inline)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
    }

    private func qrImage(_ string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
