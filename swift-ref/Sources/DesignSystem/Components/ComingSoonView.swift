import SwiftUI

/// A polished placeholder for feature modules still being built, so navigation
/// and chrome are demonstrable end-to-end. Replaced module-by-module.
struct ComingSoonView: View {
    let title: String
    let symbol: String
    var message: String?

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(OnvoColor.brand)
                .padding(26)
                .glass(.regular, in: Circle())
            Text(title)
                .font(.system(.title2, design: .rounded).weight(.bold))
            Text(message ?? "Native module coming up.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
    }
}
