import SwiftUI

/// Top-level switch between launch, the auth flow, and the signed-in shell.
/// Locale changes re-`id` the tree so RTL/LTR flips apply cleanly.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings

    /// Hold the launch screen until bootstrap has finished *and* a minimum beat
    /// has elapsed, so the splash reveal always plays through instead of flashing
    /// past on a fast cold start. Whichever of the two finishes last gates the fade.
    @State private var minSplashElapsed = false
    private var isLaunching: Bool { model.phase == .launching || !minSplashElapsed }

    var body: some View {
        Group {
            if isLaunching {
                LaunchView()
            } else if model.phase == .signedIn {
                AppShell()
                    .transition(.opacity)
            } else {
                AuthView()
                    .transition(.opacity)
            }
        }
        // Launch and auth share OnvoBackdrop, so this crossfade reads as the
        // foreground (mark → form) dissolving while the ground stays put.
        .animation(.easeInOut(duration: 0.4), value: isLaunching)
        .animation(.easeInOut(duration: 0.35), value: model.phase)
        .id(settings.locale)   // rebuild on locale switch so direction flips
        .task {
            try? await Task.sleep(for: .seconds(1.6))
            minSplashElapsed = true
        }
    }
}

/// Launch screen. Keeps the shared auth backdrop — booting into login is a
/// seamless fade, only the foreground changes — and introduces the brand with a
/// soft violet halo plus a spring-in of the onvo wordmark.
struct LaunchView: View {
    @State private var revealed = false
    @State private var showProgress = false

    var body: some View {
        ZStack {
            OnvoBackdrop()

            // Soft brand halo blooming behind the wordmark: gives the neutral mesh
            // a quiet violet center without committing to a fully branded splash.
            Circle()
                .fill(OnvoColor.brand)
                .frame(width: 320, height: 320)
                .blur(radius: 100)
                .opacity(revealed ? 0.28 : 0)
                .scaleEffect(revealed ? 1 : 0.7)
                .accessibilityHidden(true)

            Image("OnvoWordmark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(height: 56)
                .foregroundStyle(.primary)
                .opacity(revealed ? 1 : 0)
                .scaleEffect(revealed ? 1 : 0.88)
                .accessibilityLabel(OnvoConfig.Brand.appName)

            // A whisper-quiet spinner that only surfaces if the launch takes a
            // moment (slow network / session restore); a fast start dismisses the
            // splash before it ever appears.
            VStack {
                Spacer()
                ProgressView()
                    .controlSize(.small)
                    .tint(.secondary)
                    .opacity(showProgress ? 0.7 : 0)
                    .padding(.bottom, OnvoSpacing.xxl * 2)
            }
        }
        .task {
            withAnimation(.spring(response: 0.75, dampingFraction: 0.7)) {
                revealed = true
            }
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(.easeIn(duration: 0.4)) { showProgress = true }
        }
    }
}
