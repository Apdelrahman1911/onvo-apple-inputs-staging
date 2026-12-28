import SwiftUI

/// The line below a member's name when their profile link is shared. A sheet of its own.
///
/// The server also keeps an accent color, but no page draws it. It is sent back unchanged,
/// because saving replaces the whole card.
struct LinkCardEditor: View {
    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var settings
    @Environment(MembershipStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Nil until something was typed, so a refresh in the background never replaces a draft.
    @State private var draft: String?
    @State private var isSaving = false
    @State private var asksToDiscard = false

    private static let limit = 80

    private var saved: String { settings.preferences?.card?.tagline ?? "" }
    private var tagline: String { draft ?? saved }
    private var text: String { tagline.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasChanges: Bool { text != saved }
    private var isLoaded: Bool { settings.info.value != nil }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("premium.linkCard.title"), subtitle: tr("premium.linkCard.desc"), onClose: close)
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                    preview
                    if store.hasPlus { editor } else { locked }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.vertical, OnvoSpacing.md)
                .readableWidth(560)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .guardsDismissal(hasChanges || isSaving, onAttempt: close)
        .confirmationDialog(tr("membership.link.discardTitle"), isPresented: $asksToDiscard, titleVisibility: .visible) {
            Button(tr("membership.link.discard"), role: .destructive) { dismiss() }
            Button(tr("membership.link.keepEditing"), role: .cancel) {}
        }
        .task { await settings.load() }
    }

    // MARK: Preview

    /// Like a messenger shows the link.
    private var preview: some View {
        let user = app.status?.user
        let name = user?.displayName ?? user?.username ?? ""
        return VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Text(tr("premium.linkCard.preview")).onvoFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.textSecondary)
            HStack(alignment: .top, spacing: 14) {
                Avatar(url: user?.avatarUrl, name: name, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("membership.link.who", ["name": name])).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                    Text(line).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                    Text(verbatim: OnvoFormat.leftToRight("onvo.me/" + (user?.username ?? "")))
                        .onvoFont(.caption)
                        .foregroundStyle(OnvoColor.textTertiary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(OnvoSpacing.lg)
            .cardSurface(isRaised: true)
            .accessibilityElement(children: .combine)
        }
    }

    /// Without a line of their own, people see the bio, and without that a sentence of ours.
    private var line: String {
        if store.hasPlus, !text.isEmpty { return text }
        if let bio = settings.shown?.user.bio, !bio.isEmpty { return bio }
        return tr("profile.askDescription", ["username": app.status?.user.username ?? ""])
    }

    // MARK: Editing

    @ViewBuilder
    private var editor: some View {
        if isLoaded {
            VStack(alignment: .trailing, spacing: 6) {
                OnvoTextField(tr("premium.linkCard.tagline"), text: Binding(get: { tagline }, set: { draft = $0 }),
                              prompt: tr("premium.linkCard.taglinePlaceholder"))
                    .submitLabel(.done)
                    .disabled(isSaving)
                // Counts what the server counts.
                CharacterCount(text.apiLength, limit: Self.limit)
            }
            VStack(spacing: OnvoSpacing.sm) {
                OnvoButton(tr("premium.linkCard.save"), size: .large, fullWidth: true, isLoading: isSaving) {
                    save(OgPrefs(accent: accent, tagline: text.isEmpty ? nil : text))
                }
                .disabled(!hasChanges || text.apiLength > Self.limit)
                if settings.preferences?.card != nil {
                    OnvoButton(tr("premium.linkCard.reset"), kind: .plain, fullWidth: true) { save(OgPrefs(accent: nil, tagline: nil)) }
                        .disabled(isSaving)
                }
            }
        } else if let error = settings.info.error {
            InlineErrorState(error: error) { Task { await settings.load() } }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                SkeletonLine(width: 80)
                SkeletonBox().frame(height: 52)
                SkeletonBox(radius: 26).frame(height: 52)
            }
            .skeleton()
        }
    }

    private var locked: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Text(tr("premium.linkCard.lockedNote")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            PlusLock(topic: .links)
        }
    }

    /// Old apps may have saved something else, and the server would refuse the whole card for it.
    private var accent: String? {
        settings.preferences?.card?.accent.flatMap { $0.wholeMatch(of: #/#[0-9A-Fa-f]{6}/#) == nil ? nil : $0 }
    }

    private func save(_ card: OgPrefs) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await app.api.settings.setOg(accent: card.accent, tagline: card.tagline)
                await settings.load()
                draft = nil
                app.toasts.success(tr("premium.linkCard.saved"))
                isSaving = false
                dismiss()
            } catch {
                isSaving = false
                if APIError.shown(error) != nil { app.toasts.error(tr("membership.link.error")) }
                if (error as? APIError)?.httpStatus == 403 { await store.refresh() }
            }
        }
    }

    private func close() {
        guard !isSaving else { return }
        if hasChanges { asksToDiscard = true } else { dismiss() }
    }
}
