import SwiftUI

/// Email-verification nudge shown atop the shell until verified or dismissed.
///
/// Visual spec mirrors Apple's own in-app notices (Find My, iCloud, Apple ID
/// re-auth): a Liquid Glass card with an icon tile, title + subtitle stacked,
/// and a single prominent action. Capsule + cramped HStack was wrong — the
/// resend button, dismiss, and copy were all fighting for one row, which
/// reads as a toast pretending to be a banner.
struct VerifyEmailBanner: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    let onDismiss: () -> Void

    @State private var sending = false
    @State private var sent = false

    private var titleKey: String { sent ? "verifyBanner.sentTitle" : "verifyBanner.title" }
    private var bodyKey: String { sent ? "verifyBanner.sentBody" : "verifyBanner.text" }
    private var icon: String { sent ? "checkmark.seal.fill" : "envelope.badge" }

    var body: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            // Tinted icon tile — same language as the avatar+pill chrome used
            // throughout the app (profile rows, settings rows). Square-rounded,
            // brand-tinted glass.
            ZStack {
                RoundedRectangle(cornerRadius: OnvoRadius.md, style: .continuous)
                    .fill(OnvoColor.brand.opacity(0.16))
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(sent ? Color.green : OnvoColor.brand)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(tr(titleKey))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(tr(bodyKey))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !sent {
                    Button {
                        sending = true
                        Task {
                            do {
                                try await model.resendVerificationEmail()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    sent = true
                                }
                            } catch {
                                toasts.error((error as? APIError)?.message ?? tr("verifyBanner.error"))
                            }
                            sending = false
                        }
                    } label: {
                        Text(sending ? tr("verifyBanner.resendPending") : tr("verifyBanner.resend"))
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OnvoColor.brand)
                    .controlSize(.small)
                    .disabled(sending)
                    .padding(.top, 6)
                }
            }

            Spacer(minLength: 0)

            Button { onDismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle().fill(Color.primary.opacity(0.08))
                    )
            }
            .accessibilityLabel(tr("verifyBanner.dismiss"))
        }
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.vertical, OnvoSpacing.md)
        .glass(.regular, in: RoundedRectangle(cornerRadius: OnvoRadius.xxl, style: .continuous))
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.top, OnvoSpacing.xs)
    }
}
