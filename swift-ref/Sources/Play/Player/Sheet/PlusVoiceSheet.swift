import SwiftUI
import OnvoPlay

/// Why the microphone wears a plus: voice comes with rooms that are hosted with ONVO Plus.
struct PlusVoiceSheet: View {
    let ui: PlayerUI
    let onClose: () -> Void
    @State private var showsPlans = false
    @State private var gifted: Author?
    @Environment(AppModel.self) private var app

    private var isMember: Bool { ui.entry.benefits?.voiceIncluded == true }
    private var isJoiner: Bool { ui.room?.isHost == false }
    private var canExplore: Bool { !isJoiner && !isMember }

    var body: some View {
        VStack(spacing: 0) {
            // The brand reads left to right in both languages.
            SheetHeader("\u{2066}ONVO Plus\u{2069}", onClose: onClose)
            PanelPage {
                VStack(spacing: OnvoSpacing.sm) {
                    // What a room with voice looks like, with this person in the middle.
                    VoiceCrowd(url: ui.session.me?.avatarUrl, name: ui.session.me?.name, size: 66)
                        .padding(.bottom, OnvoSpacing.md)
                    Text(tr(isJoiner ? "player.voice.title" : "player.plus.title"))
                        .onvoFont(.title)
                        .foregroundStyle(OnvoColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(tr(isJoiner ? ui.joinerVoiceKey : message))
                        .onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                if !isJoiner {
                    VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                        benefit("player.plus.voice")
                        benefit("player.plus.time")
                        benefit("player.plus.rooms")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(OnvoSpacing.lg)
                    .cardSurface(isRaised: true)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Below the page, so that it is there at half the height of the screen too.
            VStack(spacing: OnvoSpacing.sm) {
                if let host { OnvoButton(tr("gift.host", ["name": host.name]), icon: .gift, size: .large, fullWidth: true) { gifted = host } }
                OnvoButton(tr(canExplore ? "player.plus.explore" : "player.plus.gotIt"), kind: host == nil ? .primary : .secondary, size: .large, fullWidth: true) {
                    if canExplore { showsPlans = true } else { onClose() }
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.md)
        }
        .sheet(item: $gifted) { GiftSheet(person: $0, isForRoom: true) }
        .onvoAnimation(OnvoMotion.fade, value: isMember)
        .task(id: isJoiner) { if !isJoiner { await ui.entry.loadBenefits() } }
        .plansOverPlayer(isPresented: $showsPlans, entry: ui.entry)
        // The room may get voice, or end, while this is open.
        .onChange(of: ui.offersPlus) { if !$1 { onClose() } }
    }

    /// Whoever sits in their room can give them what is missing.
    private var host: Author? { app.session.gifts.prices.isEmpty ? nil : ui.giftedHost }

    private var message: String {
        switch (isMember, ui.room != nil) {
        case (false, true): "player.plus.inRoom"
        case (false, false): "player.plus.solo"
        case (true, true): "player.plus.memberInRoom"
        case (true, false): "player.plus.memberSolo"
        }
    }

    private func benefit(_ key: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: OnvoSpacing.md) {
            Icon(.check, size: 18).foregroundStyle(OnvoColor.accent).accessibilityHidden(true)
            Text(tr(key)).onvoFont(.callout).foregroundStyle(OnvoColor.text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
