import SwiftUI

/// One picture before it leaves: all looks to swipe through, what is left to do in the other app, and the way there.
struct PictureStudio: View {
    let card: ShareCardModel
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership
    @State private var spot: PictureSpot
    @State private var design: ShareDesign?
    /// The looks lie where they belong. Before that the carousel would report its first one.
    @State private var isPlaced = false
    @State private var isBusy = false
    @State private var showsPlans = false

    init(card: ShareCardModel, start: PictureStop) {
        self.card = card
        _spot = State(initialValue: start.spot)
        _design = State(initialValue: start.design)
    }

    private var hasPlus: Bool { membership.hasPlus || app.status?.user.plusActive == true }
    private var shown: ShareDesign? { design ?? card.designs.first }
    private var isLocked: Bool { shown?.isPremium == true && !hasPlus }
    private var way: PictureSpot.Way { spot.way(snapID: OnvoConfig.snapClientID) }

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(spacing: OnvoSpacing.lg) {
                    stage(in: space.size)
                    looks
                    PictureSteps(keys: spot.steps(way, hasLink: card.item.url != nil), app: spot.app)
                        .padding(.horizontal, OnvoSpacing.page)
                        .readableWidth()
                }
                .padding(.top, OnvoSpacing.sm)
                .padding(.bottom, OnvoSpacing.lg)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .bottomActionBar { actions.readableWidth() }
        .background(OnvoColor.sheet)
        .navigationTitle(spot.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarTitleMenu {
            Picker(tr("share.pictures"), selection: $spot) {
                ForEach(PictureSpot.allCases) { Text(verbatim: $0.title).tag($0) }
            }
        }
        .sensoryFeedback(.selection, trigger: design)
        .task(id: Drawn(canvas: spot.canvas, isReady: card.isReady)) { await card.drawAll(on: spot.canvas) }
        .sheet(isPresented: $showsPlans) { MembershipView(focus: MembershipFocus(plan: .plus)) }
    }

    private struct Drawn: Equatable {
        let canvas: ShareCanvas
        let isReady: Bool
    }

    // MARK: Looks

    private func stage(in space: CGSize) -> some View {
        let canvas = spot.canvas
        let height = min(max(space.height * (canvas == .story ? 0.6 : 0.56), 250), 560)
        let width = min(height * canvas.ratio, space.width * 0.82)
        let scale = width / canvas.size.width
        return ScrollView(.horizontal, showsIndicators: false) {
            // Not lazy: only then does it start at the look that was tapped, however far it is.
            HStack(spacing: OnvoSpacing.md) {
                ForEach(card.designs) { design in
                    page(design, scale: scale)
                        .scrollTransition(.interactive) { page, phase in
                            page.scaleEffect(phase.isIdentity ? 1 : 0.94).opacity(phase.isIdentity ? 1 : 0.5)
                        }
                        .onTapGesture { withOnvoAnimation { self.design = design } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(design.title)
                        .accessibilityAddTraits(.isImage)
                }
            }
            .scrollTargetLayout()
        }
        .safeAreaPadding(.horizontal, max((space.width - width) / 2, 0))
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: Binding { isPlaced ? shown : nil } set: { if isPlaced, let new = $0 { design = new } })
        .frame(height: width / canvas.ratio)
        .opacity(isPlaced ? 1 : 0)
        .id(canvas)
        .task(id: canvas) {
            isPlaced = false
            // The width is only final once the page has slid in.
            guard (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
            withOnvoAnimation(OnvoMotion.fade) { isPlaced = true }
        }
    }

    @ViewBuilder
    private func page(_ design: ShareDesign, scale: CGFloat) -> some View {
        let size = spot.canvas.size
        let radius = OnvoRadius.xxl
        Group {
            if card.isReady {
                ShareCardView(design: design, data: card.data, canvas: spot.canvas)
                    .scaleEffect(scale)
                    .frame(width: size.width * scale, height: size.height * scale)
            } else {
                SkeletonBox(radius: radius).skeleton().frame(width: size.width * scale, height: size.height * scale)
            }
        }
        .onvoCorners(radius)
        .artEdge(radius)
    }

    private var looks: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: OnvoSpacing.sm) {
                    ForEach(card.designs) { look($0) }
                }
                .padding(.vertical, 3)
            }
            .contentMargins(.horizontal, OnvoSpacing.page - 3, for: .scrollContent)
            .onChange(of: design) { _, design in withOnvoAnimation { reader.scrollTo(design, anchor: .center) } }
            .onAppear { reader.scrollTo(design, anchor: .center) }
        }
    }

    private func look(_ option: ShareDesign) -> some View {
        let isOn = shown == option, needsPlus = option.isPremium && !hasPlus
        return Button { withOnvoAnimation { design = option } } label: {
            PictureThumb(card: card, design: option, canvas: spot.canvas, radius: OnvoRadius.md)
                .frame(height: 76)
                .overlay(alignment: .topTrailing) { if needsPlus { LockMark().padding(4) } }
                .padding(3)
                .overlay { RoundedRectangle.onvo(OnvoRadius.md + 3).strokeBorder(isOn ? OnvoColor.accent : .clear, lineWidth: 2) }
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(option.title)
        .accessibilityValue(needsPlus ? tr("membership.locked.hint") : "")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .id(option)
    }

    // MARK: Actions

    @ViewBuilder
    private var actions: some View {
        if isLocked {
            OnvoButton(tr("share.unlock"), icon: .lock, size: .large, fullWidth: true) { showsPlans = true }
        } else {
            HStack(spacing: OnvoSpacing.sm) {
                IconButton(.download, label: tr("share.saveImage"), surface: .fill, size: 52) {
                    guard let picture = draw() else { return }
                    Task { await app.toasts.save(picture, denied: tr("media.photosDenied")) }
                }
                IconButton(.shareExternal, label: tr("share.shareImage"), surface: .fill, size: 52) {
                    if let picture = draw() { CardShare.openSystemSheet([picture]) }
                }
                OnvoButton(tr("share.to", ["app": spot.app]), size: .large, fullWidth: true, isLoading: isBusy) { Task { await send() } }
                    .disabled(!card.isReady)
            }
        }
    }

    private func draw() -> UIImage? {
        let picture = shown.flatMap { card.picture($0, on: spot.canvas) }
        if picture == nil { app.toasts.error(tr("invite.linkFailed")) }
        return picture
    }

    private func send() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        // The button shows that it works before the drawing takes the main thread.
        try? await Task.sleep(for: .milliseconds(30))
        guard let picture = draw() else { return }
        switch await CardShare.send(picture, to: spot, way: way, link: card.item.url, text: card.item.message) {
        case .opened: Haptics.play(.success)
        case .notInstalled: app.toasts.error(tr("share.notInstalled", ["app": spot.app]))
        case .failed: app.toasts.error(tr("invite.linkFailed"))
        }
    }
}

/// What is left to do in the other app, because no app lets another one finish a post.
private struct PictureSteps: View {
    let keys: [String]
    let app: String

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            ForEach(Array(keys.enumerated()), id: \.element) { index, key in
                HStack(alignment: .firstTextBaseline, spacing: OnvoSpacing.md) {
                    Text(verbatim: "\(index + 1)")
                        .onvoLabelFont(.caption, weight: .semibold)
                        .foregroundStyle(OnvoColor.text)
                        .frame(width: 22, height: 22)
                        .background(OnvoColor.fill, in: Circle())
                    Text(tr(key, ["app": app])).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct LockMark: View {
    var body: some View {
        Image(onvo: .lock, filled: true).resizable().scaledToFit()
            .frame(width: 10, height: 10)
            .foregroundStyle(OnvoColor.onAction)
            .frame(width: 18, height: 18)
            .background(OnvoColor.lemon, in: Circle())
    }
}

extension ShareDesign {
    @MainActor var title: String { tr("share.design.\(rawValue)") }
}
