import SwiftUI

/// The artwork next to a Creator's name. A tap saves it.
struct CreatorBadgePicker: View {
    let isRaised: Bool
    /// How it looks next to the name. Off where the page shows that already.
    var showsPreview = true
    /// Called at once, and again with the old one when the server refuses it.
    var onPick: (BadgeArtwork) -> Void = { _ in }
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Shown at once, taken back when the server refuses it.
    @State private var picked: BadgeArtwork?

    private static let options: [BadgeArtwork] = [.creator, .arcade, .crown, .play, .plus]

    private var settings: SettingsStore { app.session.settings }
    private var saved: BadgeArtwork { settings.preferences?.creatorBadge.flatMap(BadgeArtwork.init(rawValue:)) ?? .creator }
    private var chosen: BadgeArtwork { picked ?? saved }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("badge.picker.title")).onvoFont(.title2).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
                Text(tr("badge.picker.text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            if showsPreview { preview }
            options
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: isRaised)
        .sensoryFeedback(.selection, trigger: picked) { _, now in now != nil }
        .task { await settings.loadIfStale() }
    }

    /// As it looks in every list.
    @ViewBuilder
    private var preview: some View {
        if let user = app.status?.user {
            let name = user.displayName ?? user.username ?? ""
            HStack(spacing: 10) {
                Avatar(url: user.avatarUrl, name: name, size: 40)
                MemberName(name, badges: [BadgeMark(artwork: chosen, meaning: .creator)])
                    .onvoAnimation(OnvoMotion.fade, value: chosen)
            }
            .padding(.vertical, OnvoSpacing.sm)
            .padding(.leading, OnvoSpacing.sm)
            .padding(.trailing, OnvoSpacing.lg)
            .background(OnvoColor.fill, in: Capsule())
        }
    }

    private var options: some View {
        // Five equal tiles, or a list when the words need the width.
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            ForEach(Self.options, id: \.self) { tile($0, isRow: typeSize >= .xxLarge) }
        }
        .disabled(!NetworkStatus.shared.isOnline)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("badge.picker.title"))
    }

    private func tile(_ art: BadgeArtwork, isRow: Bool) -> some View {
        let isOn = art == chosen
        return Button { save(art) } label: {
            (isRow ? AnyLayout(HStackLayout(spacing: OnvoSpacing.md)) : AnyLayout(VStackLayout(spacing: OnvoSpacing.sm))) {
                BadgeSeal(art, size: 32).accessibilityHidden(true)
                Text(title(art))
                    .onvoLabelFont(isRow ? .callout : .caption, weight: .semibold)
                    .foregroundStyle(isOn ? OnvoColor.text : OnvoColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if isRow { Spacer(minLength: 0) }
            }
            .padding(.vertical, 14)
            .padding(.horizontal, isRow ? 14 : 4)
            .frame(maxWidth: .infinity)
            .background(isOn ? OnvoColor.accentSoft : OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.lg))
            .overlay {
                RoundedRectangle.onvo(OnvoRadius.lg).strokeBorder(isOn ? OnvoColor.ring : .clear, lineWidth: 1.5)
            }
            .overlay(alignment: .topTrailing) {
                if isOn { Icon(.check, size: 13).foregroundStyle(OnvoColor.accent).padding(6) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .onvoAnimation(OnvoMotion.control, value: isOn)
        .accessibilityLabel(title(art))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func title(_ art: BadgeArtwork) -> String {
        switch art {
        // The sign of ONVO is the middle of its codes, and gold is for businesses and crews. None of them can be picked.
        case .creator, .onvo, .business, .crew: tr("badge.picker.creator")
        case .plus: tr("badge.picker.plus")
        case .arcade: tr("badge.arcade")
        case .crown: tr("badge.crown")
        case .play: tr("badge.play")
        }
    }

    private func save(_ art: BadgeArtwork) {
        // Before the settings are here nobody knows what is saved, so every tap counts.
        guard picked == nil, settings.info.value == nil || art != saved else { return }
        let before = saved
        picked = art
        onPick(art)
        Task {
            do {
                try await app.api.settings.setCreatorBadge(art.rawValue)
                await settings.load()
                await app.refreshStatus()
                app.session.people.ownProfileChanged()
            } catch {
                onPick(before)
                if APIError.shown(error) != nil { app.toasts.error(tr("badge.picker.error")) }
                // The plan may have ended in the meantime.
                if (error as? APIError)?.httpStatus == 403 { await store.refresh() }
            }
            picked = nil
        }
    }
}
