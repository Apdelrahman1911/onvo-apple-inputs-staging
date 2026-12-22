import SwiftUI

/// onvo Plus custom link-card (OG) editor: accent color + tagline with a live
/// preview, saved via settings.setOg. Plus-gated.
struct OGLinkCardEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    var plusActive: Bool

    @State private var accent: Color = OnvoColor.brand
    @State private var tagline = ""
    @State private var saving = false
    @State private var loaded = false

    private let swatches: [Color] = [
        OnvoColor.brand, .blue, .teal, .green, .orange, .pink, .red, .indigo,
    ]

    var body: some View {
        Form {
            Section(tr("premium.linkCard.preview")) { preview }
            if plusActive {
                Section(tr("premium.linkCard.accent")) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                        ForEach(Array(swatches.enumerated()), id: \.offset) { _, c in
                            Circle().fill(c).frame(height: 30)
                                .overlay(Circle().strokeBorder(.primary, lineWidth: accent == c ? 2 : 0))
                                .onTapGesture { accent = c }
                        }
                    }
                    ColorPicker(tr("premium.linkCard.accent"), selection: $accent, supportsOpacity: false)
                }
                Section(tr("premium.linkCard.tagline")) {
                    TextField(tr("premium.linkCard.taglinePlaceholder"), text: $tagline, axis: .vertical).lineLimit(1...3)
                }
                Section {
                    Button(saving ? tr("premium.linkCard.saving") : tr("premium.linkCard.save")) { save() }.disabled(saving)
                }
            } else {
                Section { Text(tr("premium.linkCard.lockedNote")).foregroundStyle(.secondary).font(.subheadline) }
                Section { NavigationLink(tr("premium.settings.viewPlans")) { PremiumView() } }
            }
        }
        .navigationTitle(tr("premium.linkCard.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !loaded else { return }
            if let og = try? await model.api.settings.get().preferences?.og {
                if let a = og.accent { accent = Color(hex: UInt32(a.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0x6D3DF5) }
                tagline = og.tagline ?? ""
            }
            loaded = true
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Avatar(url: model.status?.user.avatarUrl, name: model.status?.user.displayName ?? "onvo", size: 36)
                Text(model.status?.user.displayName ?? "@\(model.status?.user.username ?? "")").font(.subheadline.weight(.semibold))
            }
            Text(tagline.isEmpty ? tr("premium.linkCard.taglinePlaceholder") : tagline)
                .font(.headline).foregroundStyle(tagline.isEmpty ? .secondary : .primary)
            Capsule().fill(accent).frame(width: 120, height: 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(OnvoSpacing.md)
        .background(LinearGradient(colors: [accent.opacity(0.18), Color(.secondarySystemBackground)], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
    }

    private func save() {
        saving = true
        Task {
            do {
                _ = try await model.api.settings.setOg(accent: accent.hexString, tagline: tagline.isEmpty ? nil : tagline)
                toasts.success(tr("premium.linkCard.saved"))
            } catch {
                toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
            }
            saving = false
        }
    }
}

extension Color {
    /// Best-effort hex string for sending as an OG accent.
    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
