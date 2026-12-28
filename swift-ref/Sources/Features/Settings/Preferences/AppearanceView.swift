import SwiftUI

struct AppearanceView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(SettingsStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosesLanguage = false

    var body: some View {
        SettingsPage(tr("settings.home.appearance")) {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                header("appearance.theme")
                // Side by side only while the names fit under the pictures.
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: OnvoSpacing.md)) : AnyLayout(HStackLayout(alignment: .top, spacing: OnvoSpacing.md))
                layout { ForEach([ThemeChoice.light, .dark, .system], id: \.self, content: theme) }
                Text(tr("settings.look.text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                header("appearance.language")
                GroupedSection {
                    ActionRow(settings.locale.name, icon: .globe, accessory: .chevron) { choosesLanguage = true }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: settings.theme)
        .sheet(isPresented: $choosesLanguage) { LanguagePicker(selected: settings.locale, choose: speak) }
    }

    private func header(_ key: String) -> some View {
        Text(tr(key)).onvoFont(.headline).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
    }

    private func theme(_ choice: ThemeChoice) -> some View {
        let isOn = settings.theme == choice
        return Button { settings.setTheme(choice) } label: {
            VStack(spacing: OnvoSpacing.sm) {
                ThemePreview(choice: choice)
                    .overlay(RoundedRectangle.onvo(OnvoRadius.lg)
                        .strokeBorder(isOn ? OnvoColor.accent : OnvoColor.hairline, lineWidth: isOn ? 2.5 : 1))
                HStack(spacing: 5) {
                    if isOn { Icon(.checkCircle, filled: true, size: 16).foregroundStyle(OnvoColor.accent) }
                    Text(tr("appearance.\(choice.rawValue)"))
                        .onvoFont(.label)
                        .foregroundStyle(isOn ? OnvoColor.text : OnvoColor.textSecondary)
                }
            }
            .frame(maxWidth: 220)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("appearance.\(choice.rawValue)"))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    /// Everything is drawn again in the new language. The page stays, because the router does.
    private func speak(_ locale: AppLocale) {
        let store = store
        settings.setLocale(locale)
        Haptics.play(.select)
        Task { await store.syncLanguage(locale.rawValue) }
    }
}

/// A tiny ONVO: a bar, a cover, two lines and the lemon button.
private struct ThemePreview: View {
    let choice: ThemeChoice

    var body: some View {
        ZStack {
            switch choice {
            case .light: page.environment(\.colorScheme, .light)
            case .dark: page.environment(\.colorScheme, .dark)
            case .system:
                page.environment(\.colorScheme, .light)
                page.environment(\.colorScheme, .dark).mask(alignment: .trailing) {
                    GeometryReader { space in
                        Rectangle().frame(width: space.size.width / 2).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .frame(height: 148)
        .clipShape(RoundedRectangle.onvo(OnvoRadius.lg))
        .accessibilityHidden(true)
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Circle().fill(OnvoColor.fill).frame(width: 14, height: 14)
                Capsule().fill(OnvoColor.text).frame(width: 30, height: 5)
            }
            RoundedRectangle.onvo(8).fill(OnvoColor.cardRaised).frame(height: 48)
            Capsule().fill(OnvoColor.textSecondary).frame(height: 5).padding(.trailing, 14)
            Capsule().fill(OnvoColor.textTertiary).frame(height: 5).padding(.trailing, 34)
            Spacer(minLength: 0)
            Capsule().fill(OnvoColor.action).frame(height: 16)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OnvoColor.canvas)
    }
}

#if DEBUG
#Preview("Appearance") { NavigationStack { AppearanceView() }.previewsApp() }
#endif
