import SwiftUI

/// Who can read an anonymous question.
struct AskPrivacySheet: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                SheetHeader(tr("ask.box.who.title"))
                VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                    fact(.lock, "ask.box.who.private")
                    fact(.globe, "ask.box.who.public")
                    fact(.mapPin, "ask.box.who.hints")
                }
                .padding(.horizontal, OnvoSpacing.page)
            }
            .padding(.bottom, OnvoSpacing.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(OnvoColor.sheet)
        .presentationDetents([.height(400), .large])
        .presentationDragIndicator(.visible)
    }

    private func fact(_ icon: OnvoIcon, _ key: String) -> some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            Icon(icon, size: 22).foregroundStyle(OnvoColor.accent)
            Text(tr(key))
                .onvoFont(.callout)
                .foregroundStyle(OnvoColor.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// After the first question of a guest: what an account would add. Shown once.
struct AskJoinSheet: View {
    let name: String
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router

    var body: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.xl) {
                Icon(.checkCircle, filled: true, size: 52).foregroundStyle(OnvoColor.ring)
                VStack(spacing: OnvoSpacing.sm) {
                    Text(tr("ask.join.title")).onvoFont(.title).foregroundStyle(OnvoColor.text)
                    Text(tr("ask.join.text", ["who": name]))
                        .onvoFont(.callout)
                        .foregroundStyle(OnvoColor.textSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: OnvoSpacing.sm) {
                    OnvoButton(tr("ask.join.action"), size: .large, fullWidth: true) {
                        router.afterClosing(dismiss) { $0.asMember(.join) {} }
                    }
                    OnvoButton(tr("ask.join.later"), kind: .plain, fullWidth: true) { dismiss() }
                }
            }
            .padding(.horizontal, OnvoSpacing.xl)
            .padding(.top, OnvoSpacing.xxl)
            .padding(.bottom, OnvoSpacing.lg)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(OnvoColor.sheet)
        .presentationDetents([.height(400), .large])
        .presentationDragIndicator(.visible)
    }
}
