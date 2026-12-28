import PhotosUI
import SwiftUI

/// The look of a chat while somebody tries others on. The chat behind the sheet wears it at once.
struct ChatFitting: Equatable {
    var theme: ChatSkin?
    var photo: UIImage?
}

/// Themes in a row at the foot of the chat they are for.
struct ChatThemeSheet: View {
    let chat: ChatModel
    let saved: ChatFitting
    @Binding var fitting: ChatFitting?
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var isSaving = false
    @State private var showsPlans = false

    private var shown: ChatFitting { fitting ?? saved }
    private var hasPlus: Bool { membership.hasPlus || app.status?.user.plusActive == true }
    /// Two themes are for everybody. An own picture and the other themes are not.
    private var needsPlus: Bool { !hasPlus && (shown.photo != nil && shown.photo != saved.photo || shown.theme != saved.theme && shown.theme?.isFree == false) }

    static let height: CGFloat = 318

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("inbox.theme.title"))
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        photo
                        swatch(nil)
                        ForEach(ChatSkin.allCases) { swatch($0).id($0) }
                    }
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.vertical, 3)
                }
                .scrollIndicators(.hidden)
                .onAppear { if let theme = saved.theme { reader.scrollTo(theme, anchor: .center) } }
            }
            Text(tr(shown.photo == nil ? "inbox.theme.everybody" : "inbox.theme.onlyYou"))
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.top, OnvoSpacing.md)
            Spacer(minLength: OnvoSpacing.sm)
            OnvoButton(needsPlus ? tr("membership.action.explorePlus") : tr("inbox.theme.set"), size: .large, fullWidth: true, isLoading: isSaving, action: save)
                .disabled(shown == saved)
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.sm)
        }
        .readableWidth()
        .sensoryFeedback(.selection, trigger: shown)
        .onChange(of: pick) { take() }
        .plansSheet(isPresented: $showsPlans, focus: MembershipFocus(plan: .plus, topic: .themes))
        // Glass would mix the colors of the chat into those of the themes.
        .presentationBackground(OnvoColor.sheet)
        .presentationDetents([.height(Self.height)])
        // The chat behind it stays bright, and can be moved to look at it.
        .presentationBackgroundInteraction(.enabled)
        .presentationDragIndicator(.visible)
    }

    // MARK: Choices

    private func swatch(_ theme: ChatSkin?) -> some View {
        let isChosen = shown.photo == nil && shown.theme == theme
        return Button { fitting = ChatFitting(theme: theme) } label: {
            tile(theme?.name ?? tr("inbox.theme.none"), isChosen: isChosen) { ThemeSwatch(look: ChatLook(theme)) }
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var photo: some View {
        PhotosPicker(selection: $pick, matching: .images) {
            tile(tr("inbox.theme.photo"), isChosen: shown.photo != nil) {
                if let photo = shown.photo {
                    ThemeSwatch(look: ChatLook(shown.theme), photo: photo)
                } else {
                    OnvoColor.fill.overlay { Icon(.imagePlus, size: 26).foregroundStyle(OnvoColor.text) }
                }
            }
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(shown.photo != nil ? .isSelected : [])
    }

    private func tile(_ name: String, isChosen: Bool, @ViewBuilder _ picture: () -> some View) -> some View {
        let shape = RoundedRectangle.onvo(OnvoRadius.xl)
        return VStack(spacing: 7) {
            picture()
                .frame(width: 82, height: 116)
                .clipShape(shape)
                .overlay { shape.strokeBorder(OnvoColor.hairline, lineWidth: 1) }
                .padding(3)
                .overlay { RoundedRectangle.onvo(OnvoRadius.xl + 3).strokeBorder(isChosen ? OnvoColor.text : .clear, lineWidth: 2) }
            Text(name)
                .onvoLabelFont(.caption, weight: isChosen ? .semibold : .regular)
                .foregroundStyle(isChosen ? OnvoColor.text : OnvoColor.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(width: 88)
        .contentShape(Rectangle())
    }

    // MARK: Doing it

    private func take() {
        guard let pick else { return }
        self.pick = nil
        Task {
            guard let data = try? await pick.loadTransferable(type: Data.self), let photo = await ChatWallpapers.fitted(data) else {
                app.toasts.error(tr("media.pickFailed"))
                return
            }
            // The bubbles keep the colors they have.
            fitting = ChatFitting(theme: shown.theme, photo: photo)
        }
    }

    private func save() {
        guard !needsPlus else {
            showsPlans = true
            return
        }
        let wanted = shown
        isSaving = true
        Task {
            defer { isSaving = false }
            if wanted.theme != saved.theme, await !chat.setTheme(wanted.theme) { return }
            if wanted.photo != saved.photo { ChatWallpapers.shared.set(wanted.photo, behind: chat.chat, of: app.status?.user.id) }
            Haptics.play(.success)
            dismiss()
        }
    }
}

/// A theme in small: its ground and one bubble from each side.
struct ThemeSwatch: View {
    let look: ChatLook
    var photo: UIImage?

    var body: some View {
        ChatGround(look: look, photo: photo, zoom: 0.56).overlay {
            VStack(spacing: 7) {
                bubble(38, look.theirs).frame(maxWidth: .infinity, alignment: .leading)
                bubble(26, look.theirs).frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                LinearGradient(colors: look.mine.count == 1 ? look.mine + look.mine : look.mine, startPoint: .top, endPoint: .bottom)
                    .mask { VStack(alignment: .trailing, spacing: 7) { bubble(46, .black); bubble(32, .black) }.frame(maxWidth: .infinity, alignment: .trailing) }
                    .frame(height: 39)
            }
            .padding(9)
        }
        .accessibilityHidden(true)
    }

    private func bubble(_ width: CGFloat, _ color: Color) -> some View {
        Capsule().fill(color).frame(width: width, height: 16)
    }
}
