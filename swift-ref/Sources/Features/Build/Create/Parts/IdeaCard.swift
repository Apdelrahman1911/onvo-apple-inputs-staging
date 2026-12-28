import PhotosUI
import SwiftUI

/// Where an idea is written down, with a game and a picture to go with it.
struct IdeaCard: View {
    @Bindable var model: PlanModel
    @FocusState.Binding var isWriting: Bool
    /// Nil in a remix, which has its game: no other one, and no ideas for a new one.
    let onGame: (() -> Void)?
    /// Starts a chat with the AI.
    let onBuild: () async -> Void
    @State private var isStarting = false
    @State private var picksPicture = false
    @State private var pick: PhotosPickerItem?
    @State private var hasPictureProblem = false
    @State private var turns = 0.0
    @Environment(\.dynamicTypeSize) private var typeSize

    private var plan: GamePlan { model.plan }
    private var idea: Binding<String> { Binding(get: { model.plan.idea }, set: { model.type($0) }) }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            GrowingTextField(text: idea, prompt: tr(onGame == nil ? "build.chat.placeholder.change" : "studio.create.prompt"), lines: 3...9)
                .focused($isWriting)
                .clips(idea, to: GamePlan.ideaLimit)
                .accessibilityLabel(tr("studio.brief.idea"))
                .frame(maxWidth: .infinity, alignment: .leading)
            if plan.reference != nil || model.picture != nil { attachments.transition(.opacity) }
            if hasPictureProblem { Hint(tr("studio.create.reference.imageError"), icon: .alert, tone: .danger) }
            if plan.idea.apiLength > GamePlan.ideaLimit - 120 {
                CharacterCount(plan.idea.apiLength, limit: GamePlan.ideaLimit).frame(maxWidth: .infinity, alignment: .trailing)
            }
            controls
        }
        .padding(OnvoSpacing.lg)
        .background {
            // The light of the brand, where the work begins.
            RadialGradient(colors: [OnvoColor.brandGlow, .clear], center: .bottomTrailing, startRadius: 0, endRadius: 260)
        }
        .cardSurface()
        .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
        .overlay {
            RoundedRectangle.onvo(OnvoRadius.card).strokeBorder(OnvoColor.accent, lineWidth: 1.5).opacity(isWriting ? 1 : 0)
                .allowsHitTesting(false)
        }
        .contentShape(RoundedRectangle.onvo(OnvoRadius.card))
        .onTapGesture { isWriting = true }
        .keepsKeyboard()
        .onvoAnimation(value: plan.reference)
        .onvoAnimation(value: plan.hasPicture)
        .onvoAnimation(OnvoMotion.control, value: isWriting)
        .photosPicker(isPresented: $picksPicture, selection: $pick, matching: .images)
        .onChange(of: pick) { _, pick in
            guard let pick else { return }
            self.pick = nil
            Task {
                let image = await PickedPhoto.load(pick)
                hasPictureProblem = image == nil
                if let image { model.add(image) }
            }
        }
    }

    // MARK: Attachments

    private var attachments: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            if let reference = plan.reference { chip(of: reference) }
            if let picture = model.picture {
                HStack(spacing: OnvoSpacing.md) {
                    Image(uiImage: picture).resizable().scaledToFill()
                        .frame(width: 64, height: 40)
                        .onvoCorners(OnvoRadius.md)
                        .artEdge(OnvoRadius.md)
                        .accessibilityHidden(true)
                    Text(tr("build.picture")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    IconButton(.close, label: tr("studio.create.reference.imageRemove"), size: 32) { model.removePicture() }
                }
                .padding(OnvoSpacing.sm)
                .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
            }
            if plan.reference != nil {
                Text(tr("studio.create.remix.note")).onvoFont(.meta).foregroundStyle(OnvoColor.textTertiary)
            }
        }
    }

    private func chip(of reference: GamePlan.Reference) -> some View {
        let isMissing = model.referenceState == .missing
        let title = reference.title ?? reference.id
        return HStack(spacing: OnvoSpacing.md) {
            CoverImage(reference.cover, title: title, radius: OnvoRadius.md)
                .frame(width: 64)
                .opacity(isMissing ? 0.4 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("games.remix")).onvoFont(.caption).foregroundStyle(OnvoColor.accent)
                if model.referenceState == .loading {
                    SkeletonLine(width: 110).skeleton().frame(height: 18)
                } else {
                    Text(title).onvoFont(.label).foregroundStyle(OnvoColor.text).lineLimit(2).autoDirection(title)
                }
                if isMissing {
                    Text(tr("studio.create.reference.missing")).onvoFont(.caption).foregroundStyle(OnvoColor.danger)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            IconButton(.close, label: tr("studio.create.reference.remove"), size: 32) { model.removeReference() }
        }
        .padding(OnvoSpacing.sm)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
    }

    // MARK: Controls

    @ViewBuilder
    private var controls: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                HStack(spacing: OnvoSpacing.xs) { tools }
                go
            }
        } else {
            HStack(spacing: OnvoSpacing.xs) {
                tools
                Spacer(minLength: OnvoSpacing.sm)
                go
            }
        }
    }

    @ViewBuilder
    private var go: some View {
        if isStarting {
            ProgressView().frame(width: OnvoSize.touch, height: OnvoSize.touch)
        } else {
            IconButton(.arrowUp, label: tr("build.start"), surface: .action) {
                isStarting = true
                Task {
                    await onBuild()
                    isStarting = false
                }
            }
            .disabled(!plan.hasIdea)
        }
    }

    @ViewBuilder
    private var tools: some View {
        Menu {
            if let onGame {
                Button(action: onGame) {
                    Label(tr(plan.reference == nil ? "studio.create.reference.game" : "studio.create.reference.change"), onvo: .games)
                }
            }
            Button { picksPicture = true } label: { Label(tr("studio.create.reference.image"), onvo: .imagePlus) }
        } label: {
            Icon(.plus, size: 22)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(OnvoColor.text)
                .frame(width: 40, height: 40)
                .background(OnvoColor.fill, in: Circle())
                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(tr("studio.create.reference"))
        if model.canRoll, onGame != nil {
            IconButton(.dice, label: tr("studio.create.idea"), surface: .fill) {
                Haptics.play(.tap)
                withOnvoAnimation(OnvoMotion.pop) {
                    turns += 1
                    model.roll()
                }
            }
            .rotationEffect(.degrees(turns * 180))
        }
    }
}
