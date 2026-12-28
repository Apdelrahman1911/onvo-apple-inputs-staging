import SwiftUI

/// The top of the import: a place for the files, then what is in them, then the upload.
struct ImportStage: View {
    let model: ImportModel
    let isTargeted: Bool
    /// True asks for a folder.
    let onPick: (Bool) -> Void
    @State private var network = NetworkStatus.shared

    var body: some View {
        Group {
            switch model.files {
            case .none: empty(problem: nil)
            case .checking(let name): waiting(tr("studio.upload.checking"), detail: name)
            case .refused(let problem, let name): empty(problem: problem, name: name)
            case .ready(let game):
                switch model.work {
                case nil: checked(game)
                case .saving: waiting(tr("studio.upload.saving"), detail: game.fileName)
                case .creating: waiting(tr("studio.new.creating"), detail: game.fileName)
                case .delivering: delivering(game)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .cardSurface(isRaised: true)
        .overlay {
            RoundedRectangle.onvo(OnvoRadius.card)
                .strokeBorder(OnvoColor.accent, style: StrokeStyle(lineWidth: 2, dash: [7, 6]))
                .opacity(isTargeted ? 1 : 0)
                .allowsHitTesting(false)
        }
        .onvoAnimation(OnvoMotion.control, value: isTargeted)
    }

    // MARK: Nothing chosen

    private func empty(problem: ImportProblem?, name: String = "") -> some View {
        VStack(spacing: OnvoSpacing.lg) {
            Icon(problem == nil ? .documentZip : .alert, size: 34)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(problem == nil ? OnvoColor.accent : OnvoColor.danger)
                .frame(width: 76, height: 76)
                .background(problem == nil ? OnvoColor.accentSoft : OnvoColor.dangerSoft, in: RoundedRectangle.onvo(OnvoRadius.xxl))
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                if let problem {
                    if !name.isEmpty { fileName(name) }
                    Text(tr(problem.textKey, ["size": ImportText.limit(model.limits)])).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                } else {
                    Text(tr("studio.upload.limits", ["size": ImportText.limit(model.limits)])).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: OnvoSpacing.sm) { buttons(again: problem != nil) }
                VStack(spacing: OnvoSpacing.sm) { buttons(again: problem != nil) }
            }
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, OnvoSpacing.xxl)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func buttons(again: Bool) -> some View {
        OnvoButton(tr(again ? "studio.upload.another" : "studio.upload.file")) { onPick(false) }
        OnvoButton(tr("studio.upload.folder"), icon: .folder, kind: .secondary) { onPick(true) }
    }

    // MARK: Waiting

    private func waiting(_ text: String, detail: String) -> some View {
        VStack(spacing: OnvoSpacing.lg) {
            ProgressView().controlSize(.large).tint(OnvoColor.accent).frame(width: 76, height: 76)
            VStack(spacing: 4) {
                Text(text)
                    .onvoFont(.headline)
                    .foregroundStyle(OnvoColor.text)
                    .contentTransition(.opacity)
                fileName(detail)
            }
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, 44)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    @ViewBuilder
    private func delivering(_ game: ImportedGame) -> some View {
        switch model.delivery?.step {
        case .deploying: waiting(tr("studio.upload.deploying"), detail: game.fileName)
        case .searching: waiting(tr("studio.upload.unknown"), detail: game.fileName)
        case let step: UploadProgress(step: step, rest: model.delivery?.rest, game: game)
        }
    }

    // MARK: Checked

    private func checked(_ game: ImportedGame) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            HStack(spacing: OnvoSpacing.md) {
                Icon(icon(of: game.source), size: 24)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.accent)
                    .frame(width: 48, height: 48)
                    .background(OnvoColor.accentSoft, in: RoundedRectangle.onvo(OnvoRadius.lg))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: game.fileName).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                        .lineLimit(2).truncationMode(.middle)
                    Hint(tr("studio.upload.checked"), icon: .checkCircle, tone: .success)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                IconButton(.close, label: tr("studio.upload.remove"), size: 36) { model.clear() }
            }
            SizeBreakdown(size: game.size, limit: model.limits.bytes, isSingle: game.size.assets == 0)
            Hairline()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: OnvoSpacing.sm) { others }
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) { others }
            }
        }
        .padding(OnvoSpacing.lg)
    }

    @ViewBuilder
    private var others: some View {
        OnvoButton(tr("studio.upload.another"), kind: .secondary, size: .small) { onPick(false) }
        OnvoButton(tr("studio.upload.folder"), kind: .plain, size: .small) { onPick(true) }
    }

    private func icon(of source: ImportedGame.Source) -> OnvoIcon {
        switch source {
        case .archive: .documentZip
        case .folder: .folder
        case .page: .document
        case .script: .documentCode
        }
    }

    private func fileName(_ name: String) -> some View {
        Text(verbatim: name).onvoFont(.label).foregroundStyle(OnvoColor.text).lineLimit(2).truncationMode(.middle)
    }
}

/// Sizes as the import shows them.
@MainActor
enum ImportText {
    static func size(_ bytes: Int) -> String { OnvoFormat.bytes(bytes) }

    /// The limit as the server and the web client name it, in units of 1024.
    static func limit(_ limits: GameLimits.Build) -> String { tr("studio.upload.size.mib", ["count": limits.bytes >> 20]) }
}

/// How large the build is, and what takes the space.
struct SizeBreakdown: View {
    let size: GameSize
    let limit: Int
    let isSingle: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            VStack(alignment: .leading, spacing: 0) {
                Text(tr("studio.upload.size")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        total
                        unpacked
                        Spacer(minLength: OnvoSpacing.md)
                        left
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) { total; unpacked }
                        left
                    }
                    VStack(alignment: .leading, spacing: 2) { total; unpacked; left }
                }
            }
            bar
            FlowLayout(spacing: OnvoSpacing.lg, lineSpacing: 6) {
                ForEach(size.parts, id: \.part) { part, bytes in
                    HStack(spacing: 6) {
                        Circle().fill(color(of: part)).frame(width: 8, height: 8)
                        Text(tr("games.info.size." + part.rawValue)).foregroundStyle(OnvoColor.textSecondary)
                        Text(verbatim: text(bytes)).foregroundStyle(OnvoColor.text)
                    }
                    .onvoFont(.caption)
                }
            }
            Text(isSingle ? tr("games.info.size.single") : tr("games.info.size.assets", count: size.assets))
                .onvoFont(.caption)
                .foregroundStyle(OnvoColor.textTertiary)
        }
        .accessibilityElement(children: .combine)
    }

    private var total: some View {
        Text(verbatim: text(size.total)).onvoFont(.title).monospacedDigit().foregroundStyle(OnvoColor.text)
    }

    private var unpacked: some View {
        Text(tr("studio.upload.uncompressed")).onvoFont(.meta).foregroundStyle(OnvoColor.textTertiary)
    }

    private var left: some View {
        Text(tr("studio.upload.remaining", ["size": text(max(0, limit - size.total))])).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
    }

    private var bar: some View {
        GeometryReader { space in
            HStack(spacing: 1.5) {
                ForEach(size.parts, id: \.part) { part, bytes in
                    color(of: part)
                        // A small part still has to be seen.
                        .frame(width: max(3, space.size.width * CGFloat(bytes) / CGFloat(limit)))
                }
            }
            .frame(width: space.size.width, alignment: .leading)
        }
        .frame(height: 10)
        .background(OnvoColor.fill)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private func text(_ bytes: Int) -> String { ImportText.size(bytes) }

    private func color(of part: GameSize.Part) -> Color {
        switch part {
        case .entry: OnvoColor.ring
        case .code: OnvoColor.verified
        case .images: OnvoColor.star
        case .models: OnvoColor.heart
        case .audio: OnvoColor.warning
        case .otherFiles: OnvoColor.textTertiary
        }
    }
}
