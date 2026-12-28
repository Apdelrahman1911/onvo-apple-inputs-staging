import SwiftUI

/// "Can’t sign in?" A forgotten password gets a code by mail. Who does not know their account at all writes to us.
struct SignInHelpSheet: View {
    let onForgotPassword: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var height: CGFloat = 220

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("auth.help.title"))
            ScrollView {
                VStack(spacing: 10) {
                    way(.key, "auth.help.password") {
                        onForgotPassword()
                        dismiss()
                    }
                    way(.mail, "auth.help.account") {
                        dismiss()
                        SupportMail.findAccount()
                    }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.top, OnvoSpacing.sm)
                .padding(.bottom, OnvoSpacing.lg)
                .readableWidth(AuthLayout.column)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(height + 64)])
        .presentationDragIndicator(.visible)
    }

    private func way(_ icon: OnvoIcon, _ key: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: OnvoSpacing.md) {
                Icon(icon, size: 24)
                    .foregroundStyle(OnvoColor.text)
                    .frame(width: 48, height: 48)
                    .background(OnvoColor.fill, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr(key)).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(tr(key + ".text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(OnvoSpacing.md)
            .cardSurface(radius: OnvoRadius.xxl, isRaised: true)
            .contentShape(RoundedRectangle.onvo(OnvoRadius.xxl))
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
    }
}
