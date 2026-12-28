import SwiftUI

/// The buttons over a picture in the viewer.
struct MediaViewerControls: View {
    let item: MediaItem
    let position: Int
    let count: Int
    let close: () -> Void

    var body: some View {
        VStack {
            HStack(spacing: OnvoSpacing.sm) {
                IconButton(.close, label: tr("common.close"), surface: .clearGlass, action: close)
                Spacer(minLength: 0)
                if let url = MediaURL.resolve(item.address) {
                    SavePictureButton(url: url)
                        // A new picture starts without the last one's check mark.
                        .id(item.id)
                    ShareLink(item: PictureFile(url: url), preview: preview) {
                        Icon(.shareExternal, size: 22)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .foregroundStyle(.white)
                            .glassCircle(.clear, diameter: 40, interactive: true)
                            .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                    }
                    .accessibilityLabel(tr("media.share"))
                }
            }
            .overlay { if count > 1 { counter } }
            .padding(.horizontal, OnvoSpacing.md)
            .background(alignment: .top) {
                OnvoGradient.artTop.frame(height: 140).ignoresSafeArea().allowsHitTesting(false)
            }
            Spacer()
        }
    }

    private var counter: some View {
        Text(verbatim: "\(position) / \(count)")
            .onvoLabelFont(.meta, weight: .semibold)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(position)))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .glass(.clear, in: Capsule())
            // Position first and total second, also in Arabic.
            .environment(\.layoutDirection, .leftToRight)
            .onvoAnimation(OnvoMotion.control, value: position)
            .accessibilityHidden(true)
    }

    private var preview: SharePreview<Never, Never> { SharePreview(item.label ?? tr("media.photo")) }
}

private struct SavePictureButton: View {
    let url: URL
    @State private var isSaved = false
    @State private var isSaving = false
    @State private var problem = Problem.failed
    @State private var showsProblem = false
    @Environment(\.openURL) private var openURL

    private enum Problem { case denied, failed }

    var body: some View {
        IconButton(isSaved ? .check : .download, label: tr(isSaved ? "media.saved" : "media.save"), surface: .clearGlass) {
            guard !isSaving, !isSaved else { return }
            isSaving = true
            Task {
                await save()
                isSaving = false
            }
        }
        .contentTransition(.opacity)
        .opacity(isSaving ? 0.5 : 1)
        .sensoryFeedback(.success, trigger: isSaved) { _, saved in saved }
        .alert(tr(problem == .denied ? "media.photosDenied" : "media.saveFailed"), isPresented: $showsProblem) {
            if problem == .denied, let settings = URL(string: UIApplication.openSettingsURLString) {
                Button(tr("media.openSettings")) { openURL(settings) }
            }
            Button(tr("common.close"), role: .cancel) {}
        } message: {
            if problem == .denied { Text(tr("media.photosDeniedHint")) }
        }
    }

    private func save() async {
        do {
            try await PhotoLibrary.save(PictureFile(url: url))
            withOnvoAnimation(OnvoMotion.control) { isSaved = true }
            UIAccessibility.post(notification: .announcement, argument: tr("media.saved"))
        } catch PhotoLibrary.SaveError.denied {
            show(.denied)
        } catch {
            show(.failed)
        }
    }

    private func show(_ new: Problem) {
        problem = new
        showsProblem = true
    }
}
