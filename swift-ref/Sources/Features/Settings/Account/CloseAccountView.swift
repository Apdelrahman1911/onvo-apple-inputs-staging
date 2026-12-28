import SwiftUI

/// Closing the account: what happens, the softer way, and only then the button. Every sentence
/// here is something the server really does.
struct CloseAccountView: View {
    @State private var asksToDelete = false
    @State private var asksToDeactivate = false
    @State private var running: SettingsAPI.AccountAction?
    private var exit = AccountExit()

    var body: some View {
        SettingsPage(tr("settings.account.delete")) {
            ClosingPlanNote()
            GroupedSection {
                effect("settings.close.effects.hidden", .eyeOff)
                effect("settings.close.effects.stories", .trash)
                effect("settings.close.effects.name", .mention)
                effect("settings.close.effects.back", .undo)
            }
            VStack(spacing: OnvoSpacing.lg) {
                Text(tr("settings.close.softer"))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .multilineTextAlignment(.center)
                OnvoButton(tr("settings.account.deactivate"), icon: .eyeOff, kind: .secondary, size: .large, fullWidth: true,
                           isLoading: running == .deactivate) { asksToDeactivate = true }
                OnvoButton(tr("settings.account.delete"), kind: .destructive, size: .large, fullWidth: true,
                           isLoading: running == .delete) { asksToDelete = true }
            }
            .disabled(running != nil)
        }
        .alert(tr("settings.account.delete"), isPresented: $asksToDelete) {
            Button(tr("settings.account.delete"), role: .destructive) { close(.delete) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("settings.close.restorable.confirm")) }
        .alert(tr("settings.account.deactivate"), isPresented: $asksToDeactivate) {
            Button(tr("settings.account.deactivate"), role: .destructive) { close(.deactivate) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("settings.account.deactivateConfirmBody")) }
    }

    private func effect(_ key: String, _ icon: OnvoIcon) -> some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            Icon(icon, size: 22).foregroundStyle(OnvoColor.textSecondary).frame(minWidth: 26).accessibilityHidden(true)
            Text(tr(key)).onvoFont(.callout).foregroundStyle(OnvoColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, 11)
    }

    private func close(_ action: SettingsAPI.AccountAction) {
        running = action
        Task {
            _ = await exit.close(action)
            running = nil
        }
    }
}

#if DEBUG
#Preview("Close account") { NavigationStack { CloseAccountView() }.previewsApp() }
#endif
