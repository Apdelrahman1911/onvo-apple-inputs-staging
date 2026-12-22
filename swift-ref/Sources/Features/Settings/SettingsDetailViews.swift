import SwiftUI
import PhotosUI

/// Native iOS profile editor. A grouped `Form` (avatar header → name → bio →
/// country → links) with the primary action lifted into the nav bar: a **Save**
/// button that only appears once something has actually changed, and shows a
/// spinner while persisting. Text fields use their label as the placeholder so
/// empty fields read cleanly (Contacts-style). Social links are fully editable
/// inline — change platform via a brand-logo menu, edit URL, add, delete — and
/// persist with the profile on Save.
struct EditProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Bindable var vm: SettingsModel

    /// Profile already loaded in memory (the profile page). Used to fill the form
    /// instantly while the authoritative settings payload refreshes in the
    /// background. Optional — entries without it (e.g. Settings) fall back to
    /// `model.status`, then to the fetched payload.
    var prefill: Profile? = nil

    /// Mutable, identity-stable link model so each row gets its own binding (for
    /// inline editing) and reliable add / delete.
    struct EditableLink: Identifiable {
        let id = UUID()
        var type: String
        var url: String
        var title: String?
    }

    @State private var displayName = ""
    @State private var firstName = ""
    @State private var bio = ""
    @State private var country = ""

    // Social links — fully editable inline; persisted with the profile on Save.
    @State private var links: [EditableLink] = []

    @State private var avatarPick: PhotosPickerItem?
    @State private var avatarImage: UIImage?
    @State private var avatarCrop: CropCandidate?
    @State private var avatarChanged = false
    @State private var existingAvatarUrl: String?

    @State private var saving = false
    @State private var seeded = false     // hydrated from the authoritative payload
    @State private var prefilled = false  // filled from in-memory data (prefill / status)

    // Baseline captured on load and after each successful save. The header Save
    // button is shown only while the live values differ from this snapshot.
    @State private var baseName = ""
    @State private var baseFirst = ""
    @State private var baseBio = ""
    @State private var baseCountry = ""
    @State private var baseLinks: [EditableLink] = []

    private static let bioLimit = 280

    private var isDirty: Bool {
        avatarChanged
            || displayName != baseName
            || firstName != baseFirst
            || bio != baseBio
            || country != baseCountry
            || linkKeys(links) != linkKeys(baseLinks)
    }

    /// Content fingerprint for the dirty check (ignores the per-row UUID).
    private func linkKeys(_ ls: [EditableLink]) -> [String] {
        ls.map { "\($0.type)\u{1}\($0.url)" }
    }

    var body: some View {
        Form {
            avatarSection
            Section {
                TextField(tr("settings.profileForm.displayName"), text: $displayName)
                    .textContentType(.name)
                TextField(tr("settings.profileForm.firstName"), text: $firstName)
                    .textContentType(.givenName)
            }
            Section {
                TextField("", text: $bio, axis: .vertical)
                    .lineLimit(3...6)
                    .onChange(of: bio) { _, new in
                        if new.count > Self.bioLimit { bio = String(new.prefix(Self.bioLimit)) }
                    }
            } header: {
                Text(tr("settings.profileForm.bio"))
            } footer: {
                Text(tr("settings.profileForm.bioCount", ["count": bio.count]))
            }
            Section {
                TextField(tr("settings.account.country"), text: $country)
                    .textContentType(.countryName)
            }
            linksSection
        }
        .navigationTitle(tr("settings.profile.title"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            if isDirty {
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button(tr("settings.account.save"), action: save).fontWeight(.semibold)
                    }
                }
            } else if vm.loading && !seeded {
                // Fields are already filled from memory; this signals that the
                // freshest data is still refreshing in the background.
                ToolbarItem(placement: .topBarTrailing) { ProgressView() }
            }
        }
        // Fill instantly from whatever's already in memory, then load + reconcile
        // with the authoritative payload (no empty form, no close/reopen needed).
        .onAppear { prefillIfNeeded() }
        .task { await vm.load(model.api); seed() }
        .onChange(of: vm.info?.user.id) { seed() }
        .onChange(of: avatarPick) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                    avatarCrop = CropCandidate(image: ui)
                }
            }
        }
        .fullScreenCover(item: $avatarCrop) { c in
            ImageCropper(image: c.image, aspect: 1, targetWidth: 600) { cropped in
                avatarImage = cropped
                avatarChanged = true
            }
        }
    }

    /// Centered tappable avatar with a camera badge — the native "edit photo"
    /// header. Sits on the grouped background (clear row) so it floats.
    private var avatarSection: some View {
        Section {
            VStack(spacing: OnvoSpacing.sm) {
                PhotosPicker(selection: $avatarPick, matching: .images) {
                    ZStack(alignment: .bottomTrailing) {
                        avatarThumb
                        Image(systemName: "camera.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(OnvoColor.brand, in: Circle())
                            .overlay(Circle().strokeBorder(Color(.systemGroupedBackground), lineWidth: 2))
                    }
                }
                .buttonStyle(.plain)
                Text(tr("settings.profileForm.changePhoto"))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(OnvoColor.brand)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, OnvoSpacing.sm)
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder private var avatarThumb: some View {
        if let avatarImage {
            Image(uiImage: avatarImage).resizable().scaledToFill()
                .frame(width: 92, height: 92).clipShape(Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.06)))
        } else {
            Avatar(url: existingAvatarUrl, name: displayName.isEmpty ? "?" : displayName, size: 92)
        }
    }

    /// Fill the form from data already in memory before the network payload lands,
    /// so the editor opens populated instead of blank. Prefers the profile page's
    /// loaded `Profile`; otherwise seeds name + avatar from `model.status`.
    private func prefillIfNeeded() {
        guard vm.info == nil, !seeded, !prefilled else { return }
        if let p = prefill {
            apply(displayName: p.displayName, givenName: p.givenName, bio: p.bio,
                  country: p.country, avatarUrl: p.avatarUrl,
                  links: p.links.map { EditableLink(type: $0.type.rawValue, url: $0.url, title: nil) })
            prefilled = true
        } else if let u = model.status?.user {
            apply(displayName: u.displayName, givenName: nil, bio: nil,
                  country: nil, avatarUrl: u.avatarUrl, links: [])
            prefilled = true
        }
    }

    /// Hydrate from the authoritative settings payload once it arrives. Won't
    /// clobber edits the user already made against the instant prefill.
    private func seed() {
        guard let u = vm.info?.user, !seeded else { return }
        guard !isDirty else { seeded = true; return }
        apply(displayName: u.displayName, givenName: u.givenName, bio: u.bio,
              country: u.country, avatarUrl: u.avatarUrl,
              links: (vm.info?.links ?? []).map { EditableLink(type: $0.type, url: $0.url, title: $0.title) })
        seeded = true
    }

    /// Push a set of source values into the editable fields + reset the baseline.
    private func apply(displayName: String?, givenName: String?, bio: String?,
                       country: String?, avatarUrl: String?, links: [EditableLink]) {
        self.displayName = displayName ?? ""
        self.firstName = givenName ?? ""
        self.bio = bio ?? ""
        self.country = country ?? ""
        self.existingAvatarUrl = avatarUrl
        self.links = links
        captureBaseline()
    }

    /// Snapshot the current values as the "clean" baseline (clears the dirty flag).
    private func captureBaseline() {
        baseName = displayName; baseFirst = firstName
        baseBio = bio; baseCountry = country
        baseLinks = links
        avatarChanged = false
    }

    // MARK: - Links (inline editable; saved with the profile on Save)

    private var linksSection: some View {
        Section {
            ForEach($links) { $link in
                let type = LinkType(rawValue: link.type) ?? .ig
                HStack(spacing: OnvoSpacing.md) {
                    // Platform picker — the button shows the real brand logo (in
                    // that platform's colour) so you can tell at a glance which
                    // network a row points at, and the menu lists every platform
                    // with its own logo + name.
                    Menu {
                        ForEach(LinkType.allCases, id: \.self) { t in
                            Button {
                                link.type = t.rawValue
                            } label: {
                                Label {
                                    Text(t.label)
                                } icon: {
                                    Image(SocialBrand.asset(t)).renderingMode(.template)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(SocialBrand.asset(type)).renderingMode(.template).resizable().scaledToFit()
                                .frame(width: 22, height: 22)
                                .foregroundStyle(SocialBrand.glyphColor(type))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        }
                    }
                    TextField(type.label, text: $link.url)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        withAnimation(.snappy) { links.removeAll { $0.id == link.id } }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .onDelete { links.remove(atOffsets: $0) }

            Button {
                withAnimation(.snappy) { links.append(EditableLink(type: LinkType.ig.rawValue, url: "")) }
            } label: {
                Label(tr("settings.profileForm.addLink"), systemImage: "plus.circle.fill")
                    .foregroundStyle(OnvoColor.brand)
            }
        } header: {
            Text(tr("settings.profileForm.links"))
        }
    }

    private func save() {
        saving = true
        Task {
            // Drop empty rows (e.g. a freshly-added link the user left blank).
            links.removeAll { $0.url.trimmingCharacters(in: .whitespaces).isEmpty }
            do {
                // Upload if the user picked a new photo, then send the CDN
                // file_id (not the URL) so the API validates the record via
                // Oblien: namespace = the caller's uid + metadata.kind = avatar.
                let avatarUploadId: String? = if let avatarImage {
                    try await MediaUploader.upload(image: avatarImage, kind: .avatar, api: model.api).fileId
                } else { nil }
                try await model.api.settings.updateProfile(
                    displayName: displayName, givenName: firstName, bio: bio,
                    avatarUploadId: avatarUploadId, country: country)
                try await model.api.settings.setLinks(
                    links.map { SettingsAPI.LinkInput(type: $0.type, url: $0.url, title: $0.title) })
                await model.refreshStatus()
                toasts.success(tr("settings.profileForm.saved"))
                captureBaseline()   // values are now persisted → hide Save again
            } catch {
                toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
            }
            saving = false
        }
    }
}

struct AccountView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @Bindable var vm: SettingsModel
    @State private var confirmAction: SettingsAPI.AccountAction?

    @State private var gender: String = ""

    var body: some View {
        Form {
            Section(tr("settings.account.signInCardTitle")) {
                NavigationLink { EditFieldView(field: .username, initial: vm.info?.user.username ?? "") } label: {
                    row(tr("settings.account.username"), vm.info?.user.username)
                }
                NavigationLink { EditFieldView(field: .email, initial: vm.info?.user.email ?? "") } label: {
                    row(tr("settings.account.email"), vm.info?.user.email)
                }
                NavigationLink { EditFieldView(field: .phone, initial: vm.info?.user.phone ?? "") } label: {
                    row(tr("settings.account.phone"), vm.info?.user.phone)
                }
                Picker(tr("settings.account.gender"), selection: $gender) {
                    Text(tr("settings.account.notSet")).tag("")
                    Text(tr("settings.account.genderMale")).tag("male")
                    Text(tr("settings.account.genderFemale")).tag("female")
                    Text(tr("settings.account.genderOther")).tag("other")
                }
                .onChange(of: gender) { _, new in
                    guard new != (vm.info?.user.gender ?? "") else { return }
                    Task {
                        do { try await model.api.settings.setGender(new) }
                        catch { toasts.error((error as? APIError)?.message ?? tr("toast.networkError")) }
                    }
                }
            }
            Section {
                NavigationLink(tr("settings.account.changePassword")) { ChangePasswordView() }
            }
            Section(tr("settings.account.dangerZone")) {
                Button(tr("settings.account.deactivate")) { confirmAction = .deactivate }
                Button(tr("settings.account.delete"), role: .destructive) { confirmAction = .delete }
            }
        }
        .navigationTitle(tr("settings.account.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if gender.isEmpty { gender = vm.info?.user.gender ?? "" } }
        // A centered, blocking alert (not a bottom action sheet) — the right weight
        // for irreversible account actions. `presenting:` passes the unwrapped
        // action into the closures so the labels/handler never read a nil
        // `confirmAction` while the alert animates out.
        .alert(
            confirmAction == .delete ? tr("settings.account.delete") : tr("settings.account.deactivate"),
            isPresented: Binding(get: { confirmAction != nil }, set: { if !$0 { confirmAction = nil } }),
            presenting: confirmAction
        ) { action in
            Button(action == .delete ? tr("settings.account.delete") : tr("settings.account.deactivate"),
                   role: .destructive) { perform(action) }
            Button(tr("common.cancel"), role: .cancel) { confirmAction = nil }
        } message: { action in
            Text(action == .delete ? tr("settings.account.deleteConfirmBody") : tr("settings.account.deactivateConfirmBody"))
        }
    }

    private func row(_ label: String, _ value: String?) -> some View {
        HStack { Text(label); Spacer(); Text(value ?? tr("settings.account.notSet")).foregroundStyle(.secondary) }
    }
    private func perform(_ action: SettingsAPI.AccountAction) {
        Task {
            do { try await model.api.settings.deleteAccount(action: action) }
            catch { toasts.error((error as? APIError)?.message ?? tr("toast.networkError")); return }
            await model.logout(); dismiss()
        }
    }
}

struct ChangePasswordView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @State private var current = ""
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var working = false

    var body: some View {
        Form {
            Section {
                SecureField(tr("settings.password.currentPlaceholder"), text: $current).textContentType(.password)
                SecureField(tr("settings.password.newPlaceholder"), text: $newPassword).textContentType(.newPassword)
                SecureField(tr("settings.password.confirmPlaceholder"), text: $confirm).textContentType(.newPassword)
            }
            Section {
                Button(working ? tr("settings.password.submitPending") : tr("settings.password.submit")) { submit() }
                    .disabled(working)
            }
        }
        .navigationTitle(tr("settings.account.changePassword"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func submit() {
        guard newPassword.count >= 8 else { toasts.error(tr("settings.password.errorLength")); return }
        guard newPassword == confirm else { toasts.error(tr("settings.password.errorMatch")); return }
        working = true
        Task {
            do { try await model.api.auth.changePassword(current: current, new: newPassword)
                 toasts.success(tr("settings.password.success")) }
            catch { toasts.error((error as? APIError)?.message ?? tr("toast.networkError")) }
            working = false
        }
    }
}

struct SessionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @State private var devices: [DeviceRow] = []
    @State private var loading = false
    @State private var revoking: DeviceRow?

    var body: some View {
        List {
            ForEach(devices) { device in
                HStack(alignment: .top, spacing: OnvoSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(device.deviceModel ?? device.platform ?? "Device").font(.subheadline.weight(.semibold))
                            if device.isCurrent {
                                Text(tr("settings.sessions.thisDevice")).font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(OnvoColor.brand.opacity(0.15), in: Capsule()).foregroundStyle(OnvoColor.brand)
                            }
                        }
                        Text([device.platform, device.ipAddress].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                        if let last = device.lastSeenAt {
                            Text(tr("settings.sessions.lastSeen", ["when": RelativeTime.short(last)]))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: OnvoSpacing.sm)
                    Button(role: .destructive) { revoking = device } label: {
                        Text(tr("settings.sessions.logOut")).font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    .tint(.red)
                }
                .swipeActions {
                    Button(tr("settings.sessions.logOut"), role: .destructive) { revoking = device }
                }
            }
            if loading { ProgressView().frame(maxWidth: .infinity) }
        }
        .overlay { if devices.isEmpty, !loading { ContentUnavailableView(tr("settings.sessions.empty"), systemImage: "laptopcomputer") } }
        .navigationTitle(tr("settings.sessions.title"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            tr("settings.sessions.logOut"),
            isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
            titleVisibility: .visible,
            presenting: revoking
        ) { device in
            Button(tr("settings.sessions.logOut"), role: .destructive) { Task { await revoke(device) } }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { device in
            Text(device.isCurrent
                 ? tr("settings.sessions.logOutCurrentBody")
                 : tr("settings.sessions.logOutBody"))
        }
        .task { await load() }
    }

    private func load() async {
        loading = true; defer { loading = false }
        devices = (try? await model.api.devices.list()) ?? []
    }
    private func revoke(_ device: DeviceRow) async {
        if device.isCurrent { await model.logout(); return }
        guard let idx = devices.firstIndex(where: { $0.id == device.id }) else { return }
        let removed = devices.remove(at: idx)
        do { try await model.api.devices.revoke(id: device.id) }
        catch {
            devices.insert(removed, at: min(idx, devices.count))
            toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }
}
