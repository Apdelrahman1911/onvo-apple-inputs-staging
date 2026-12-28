import PhotosUI
import SwiftUI

/// Everything about the own profile on one page: a sheet from the You tab, a page in Settings.
struct ProfileEditor: View {
    @Environment(AppModel.self) private var app

    var body: some View { ProfileEditorPage(api: app.api) }
}

private struct ProfileEditorPage: View {
    @State private var model: ProfileEditorModel
    @State private var asksToDiscard = false
    @State private var showsPublicPage = false

    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var settings
    @Environment(Relationships.self) private var people
    @Environment(\.dismiss) private var dismiss

    init(api: OnvoAPI) { _model = State(initialValue: ProfileEditorModel(api: api)) }

    var body: some View {
        content
            .background(OnvoColor.sheet.ignoresSafeArea())
            .navigationTitle(tr("profile.editShort"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden()
            .toolbar { toolbar }
            .interactiveDismissDisabled(model.hasChanges || model.isSaving)
            .task { await model.load(settings) }
            .uploadLimitAlert($model.uploadLimit)
            .confirmationDialog(tr("editProfile.discard.title"), isPresented: $asksToDiscard, titleVisibility: .visible) {
                Button(tr("editProfile.discard.action"), role: .destructive) { dismiss() }
                Button(tr("editProfile.discard.keep"), role: .cancel) {}
            }
            .sheet(isPresented: $showsPublicPage) {
                SafariView(url: ProfileAddress.url(model.user?.username ?? "", site: OnvoConfig.webBaseURL)).ignoresSafeArea()
            }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(tr("confirm.cancel")) { if model.hasChanges { asksToDiscard = true } else { dismiss() } }
                .disabled(model.isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(tr(model.isSaving ? "settings.profileForm.savePending" : "editProfile.saveShort"), action: save)
                .fontWeight(.semibold)
                .disabled(!model.canSave)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let draft = Binding($model.draft), let user = model.user {
            form(draft, user)
        } else if model.loadError != nil {
            EmptyState(art: NetworkStatus.shared.isOnline ? .broken : .offline, title: tr("editProfile.loadError"),
                       message: tr("error.hint")) {
                OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary) { Task { await model.load(settings) } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView { EditorSkeleton() }.scrollDisabled(true)
        }
    }

    private func form(_ draft: Binding<ProfileDraft>, _ user: SettingsInfo.User) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.section) {
                EditorCover(model: model, draft: draft, user: user)
                Group {
                    if model.failure == .save {
                        InfoNote(tr("settings.profileForm.saveError"), icon: .alert, tone: .danger)
                    }
                    fields(draft)
                    EditorInterests(draft: draft)
                    if !model.looks.isEmpty {
                        EditorSkins(skin: draft.skin, looks: model.looks, canPreview: !model.hasChanges && user.username != nil) { showsPublicPage = true }
                    }
                    display(draft, user)
                    EditorLinks(draft: draft)
                }
                .padding(.horizontal, OnvoSpacing.page)
            }
            .padding(.bottom, OnvoSpacing.xxl)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .disabled(model.isSaving)
        .onvoAnimation(value: model.failure)
    }

    private func fields(_ draft: Binding<ProfileDraft>) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            OnvoTextField(tr("settings.profileForm.displayName"), text: draft.displayName, limit: ProfileDraft.Limit.displayName)
                .textContentType(.name)
            OnvoTextField(tr("settings.profileForm.firstName"), text: draft.givenName, limit: ProfileDraft.Limit.givenName)
                .textContentType(.givenName)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(tr("settings.profileForm.bio")).onvoFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Spacer()
                    CharacterCount(draft.wrappedValue.bio.utf16.count, limit: ProfileDraft.Limit.bio)
                }
                GrowingTextField(text: draft.bio, prompt: "", lines: 3...8)
                    .accessibilityLabel(tr("settings.profileForm.bio"))
                    .padding(.horizontal, OnvoSpacing.lg)
                    .padding(.vertical, 14)
                    .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
            }
        }
    }

    private func display(_ draft: Binding<ProfileDraft>, _ user: SettingsInfo.User) -> some View {
        let country = OnvoCountry.byCode[user.country?.uppercased() ?? ""]
        return GroupedSection(tr("editProfile.display.title"), isRaised: true) {
            ToggleRow(tr("editProfile.display.country"),
                      detail: country.map { tr("editProfile.display.countryText", ["country": $0.name()]) }
                          ?? tr("editProfile.display.noCountry"),
                      isOn: draft.showCountry)
                .disabled(country == nil)
            ToggleRow(tr("setup.showGender"), isOn: draft.showGender)
            ToggleRow(tr("editProfile.display.room"), detail: tr("editProfile.display.roomText"), isOn: draft.showRoom)
            ToggleRow(tr("editProfile.display.smallPhoto"), isOn: draft.smallAvatar)
        }
    }

    private func save() {
        Task {
            guard await model.save() else {
                // Leaving now must not show the old profile behind the sheet.
                if model.isPartlySaved { people.ownProfileChanged() }
                return
            }
            app.toasts.success(tr("settings.profileForm.saved"))
            dismiss()
            people.ownProfileChanged()
            await app.refreshStatus()
            await settings.load()
        }
    }
}

private struct EditorSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            SkeletonBox(radius: 0).frame(height: 150)
            Group {
                SkeletonCircle(size: 86)
                ForEach(0..<3) { _ in
                    VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                        SkeletonLine(width: 96)
                        SkeletonBox().frame(height: 52)
                    }
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        .skeleton()
    }
}

#if DEBUG
#Preview("Edit profile") {
    NavigationStack { ProfileEditor() }.previewsApp()
}
#endif
