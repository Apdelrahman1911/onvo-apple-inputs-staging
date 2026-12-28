import SwiftUI

/// How far an upload is, in the three steps that it takes.
struct UploadProgress: View {
    /// Nil for the moment before the first step.
    let step: GameDelivery.Step?
    let rest: GameDelivery.Rest?
    let game: ImportedGame
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: OnvoSpacing.sm) {
                    if rest != nil {
                        Icon(rest == .offline ? .offline : .pause, size: 24).foregroundStyle(OnvoColor.warning).accessibilityHidden(true)
                    } else if stage != 1 {
                        ProgressView().tint(OnvoColor.accent).accessibilityHidden(true)
                    }
                    Text(title)
                        .onvoFont(.title)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(OnvoColor.text)
                }
                Text(verbatim: game.fileName).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).lineLimit(1).truncationMode(.middle)
            }
            VStack(spacing: OnvoSpacing.sm) {
                HStack(spacing: 6) { ForEach(0..<3, id: \.self, content: bar) }
                HStack(alignment: .top, spacing: 6) { ForEach(0..<3, id: \.self, content: name) }
            }
            .accessibilityHidden(true)
            Text(note).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(OnvoSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onvoAnimation(OnvoMotion.control, value: step)
        .onvoAnimation(OnvoMotion.control, value: rest)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        // The number changes too often to be read out. These say when something else happens.
        .onChange(of: stage) { AccessibilityNotification.Announcement(title).post() }
        .onChange(of: rest) { AccessibilityNotification.Announcement(title).post() }
    }

    // MARK: Words

    private var stage: Int {
        switch step {
        case .sending: 1
        case .verifying: 2
        default: 0
        }
    }

    private var title: String {
        if rest != nil { return tr("studio.upload.paused") }
        return switch step {
        case .sending(let part): tr("studio.upload.sending", ["percent": "\(Int((part * 200).rounded()) / 2)%"])
        case .verifying: tr("studio.upload.verifying")
        default: tr("studio.upload.preparing")
        }
    }

    private var note: String {
        switch rest {
        case .offline: tr("studio.upload.paused.offline")
        case .unavailable: tr("studio.upload.paused.unavailable")
        case nil: tr("studio.upload.stay")
        }
    }

    // MARK: Steps

    private func part(_ index: Int) -> Double {
        if index != stage { return index < stage ? 1 : 0 }
        switch step {
        case .preparing(let part), .sending(let part): return part
        case .verifying: return 1
        default: return 0
        }
    }

    @ViewBuilder
    private func bar(_ index: Int) -> some View {
        // Nobody knows how long the check takes, so its bar only shows that it goes on.
        if index == 2, stage == 2, rest == nil, !reduceMotion {
            track(index).phaseAnimator([1, 0.45]) { $0.opacity($1) } animation: { _ in .easeInOut(duration: 0.9) }
        } else {
            track(index)
        }
    }

    private func track(_ index: Int) -> some View {
        Capsule()
            .fill(OnvoColor.fillPressed)
            .overlay {
                GeometryReader { space in
                    Capsule()
                        .fill(rest == nil ? OnvoColor.accent : OnvoColor.textTertiary)
                        .frame(width: space.size.width * part(index))
                }
            }
            .clipShape(Capsule())
            .frame(height: 6)
    }

    private func name(_ index: Int) -> some View {
        Text(tr(["studio.upload.step.prepare", "studio.upload.step.send", "studio.upload.step.verify"][index]))
            .onvoFont(.caption)
            .foregroundStyle(index == stage ? OnvoColor.text : OnvoColor.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#if DEBUG
#Preview("Steps") {
    let folder = try! ImportFolder()
    let game = ImportedGame([GameFile(path: "index.html", bytes: 184_000_000, url: folder.place())], source: .archive,
                            fileName: "Night run.zip", folder: folder)
    return ScrollView {
        VStack(spacing: OnvoSpacing.lg) {
            UploadProgress(step: .preparing(0.4), rest: nil, game: game).cardSurface(isRaised: true)
            UploadProgress(step: .sending(0.62), rest: nil, game: game).cardSurface(isRaised: true)
            UploadProgress(step: .sending(0.62), rest: .offline, game: game).cardSurface(isRaised: true)
            UploadProgress(step: .verifying, rest: nil, game: game).cardSurface(isRaised: true)
        }
        .padding(OnvoSpacing.page)
    }
}
#endif
