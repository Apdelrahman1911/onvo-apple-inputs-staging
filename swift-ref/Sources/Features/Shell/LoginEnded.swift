import SwiftUI

/// Above the tabs after the server ended a login: what happened, that nothing is lost, and the way
/// back. The app itself stays open as for any guest.
struct LoginEndedCard: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZStack {
            if let ending = model.ended {
                card(ending).transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .background(OnvoColor.canvas)
        .onvoAnimation(value: model.ended)
    }

    private func card(_ ending: LoginEnding) -> some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            if !typeSize.isAccessibilitySize {
                Icon(ending == .blocked ? .lock : .signOut, size: 22)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.accent)
                    .frame(width: 44, height: 44)
                    .background(OnvoColor.accentSoft, in: Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("auth.ended.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(tr(ending == .blocked ? "auth.ended.blocked" : "auth.ended.expired"))
                        .onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: OnvoSpacing.sm) {
                    if ending == .blocked {
                        OnvoButton(tr("auth.menu.support"), size: .small) { SupportMail.write() }
                    } else {
                        OnvoButton(tr("auth.ended.signIn"), size: .small) { router.asMember(.general) {} }
                    }
                    OnvoButton(tr("auth.ended.later"), kind: .secondary, size: .small) { model.ended = nil }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(OnvoSpacing.lg)
        .background(OnvoColor.card, in: RoundedRectangle.onvo(OnvoRadius.card))
        .frame(maxWidth: OnvoSize.readable)
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.sm)
        .accessibilityElement(children: .contain)
    }
}

/// After a sign-out that the server could not be told about.
struct UnheardSignOutAlert: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.alert(
            tr("auth.unheard.title"),
            isPresented: Binding(get: { model.unheardSignOut != nil }, set: { if !$0 { model.unheardSignOut = nil } }),
            presenting: model.unheardSignOut
        ) { _ in
            Button(tr("common.done"), role: .cancel) {}
        } message: { signOut in
            Text(tr(signOut == .everywhere ? "auth.unheard.everywhere" : "auth.unheard.device"))
        }
    }
}

#if DEBUG
#Preview("Ended") {
    let model = AppModel()
    model.ended = .expired
    return LoginEndedCard().previewsApp().environment(model)
}

#Preview("Blocked, Arabic") {
    let model = AppModel()
    model.ended = .blocked
    return LoginEndedCard().previewsApp().environment(model).environment(\.layoutDirection, .rightToLeft)
}
#endif
