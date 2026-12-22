import SwiftUI

/// "Who asked" — onvo Plus sender hint (id / country / device) + on-demand
/// approximate location, presented as a full-screen modal styled like the Plus
/// paywall. Non-Plus recipients see a locked upsell.
struct SenderInfoSheet: View {
    let message: Message
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var location: SenderLocation?
    @State private var loadingLocation = false
    @State private var showPremium = false

    private var revealed: (id: String?, country: String?, device: String?)? {
        if case .revealed(let id, let country, let device) = message.senderHint { return (id, country, device) }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: OnvoSpacing.lg) {
                    hero
                    if let r = revealed { revealedContent(r) } else { lockedUpsell }
                }
                .frame(maxWidth: .infinity)
                .padding(OnvoSpacing.lg)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(tr("inbox.senderInfo.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                    }
                    .accessibilityLabel(tr("common.done"))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showPremium) { PremiumSheet() }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: OnvoSpacing.sm) {
            // The anon asker's face — the API-declared guest avatar, brand-ringed.
            Avatar(url: model.status?.guestAvatarUrl, name: tr("guest.name"), size: 76,
                   isGuest: model.status?.guestAvatarUrl == nil)
                .padding(4)
                .overlay(Circle().strokeBorder(OnvoColor.brandGradient, lineWidth: 2.5))
                .shadow(color: OnvoColor.brandGlow, radius: 12, y: 4)
            Text(revealed != nil ? tr("inbox.senderInfo.subtitle") : tr("inbox.hint.bannerTitle"))
                .font(.title3.weight(.bold)).multilineTextAlignment(.center)
            Text(revealed != nil ? tr("inbox.senderInfo.approx") : tr("inbox.senderInfo.lockedSubtitle"))
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.top, OnvoSpacing.sm)
    }

    // MARK: Revealed (Plus)

    @ViewBuilder private func revealedContent(_ r: (id: String?, country: String?, device: String?)) -> some View {
        let idText = r.id.map { $0.hasPrefix("#") ? $0 : "#\($0)" } ?? "—"
        let locationText = location?.city ?? location?.country ?? r.country ?? tr("inbox.hint.unknownLocation")
        let deviceText = r.device ?? tr("inbox.hint.unknownDevice")
        VStack(spacing: OnvoSpacing.md) {
            infoCard {
                infoRow("number", tr("inbox.senderInfo.senderId"), idText)
                Divider()
                infoRow("location.fill", tr("inbox.senderInfo.location"), locationText)
                Divider()
                infoRow("iphone", tr("inbox.senderInfo.device"), deviceText)
            }
            Button {
                loadingLocation = true
                Task {
                    location = try? await model.api.messages.senderLocation(messageId: message.id)
                    loadingLocation = false
                }
            } label: {
                HStack {
                    Label(tr("inbox.senderInfo.view"), systemImage: "mappin.and.ellipse")
                    if loadingLocation { Spacer(); ProgressView() }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .disabled(loadingLocation)
        }
    }

    // MARK: Locked upsell

    private var lockedUpsell: some View {
        VStack(spacing: OnvoSpacing.md) {
            Text(tr("inbox.hint.bannerBody")).font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            infoCard {
                lockedRow("number", tr("inbox.senderInfo.senderId"))
                Divider()
                lockedRow("location.fill", tr("inbox.senderInfo.location"))
                Divider()
                lockedRow("iphone", tr("inbox.senderInfo.device"))
            }
            Button { showPremium = true } label: {
                Label(tr("inbox.hint.bannerCta"), systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).foregroundStyle(.white)
            }
            .buttonStyle(.glassProminent)
            Text(tr("premium.secure")).font(.caption2).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Pieces

    private func infoCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: OnvoSpacing.sm) { content() }
            .padding(OnvoSpacing.md)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
    }

    private func infoRow(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            Image(systemName: icon).foregroundStyle(OnvoColor.brand).frame(width: 26)
            Text(label).font(.subheadline)
            Spacer()
            Text(value).font(.subheadline.weight(.medium))
        }
    }

    private func lockedRow(_ icon: String, _ label: String) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            Image(systemName: icon).foregroundStyle(OnvoColor.brand).frame(width: 26)
            Text(label).font(.subheadline)
            Spacer()
            Text("Hidden").font(.subheadline).foregroundStyle(.secondary).redacted(reason: .placeholder)
            Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
        }
    }
}
