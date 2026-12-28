import SwiftUI

/// What a step can start. The host does it, because every way in ends in the same place.
@MainActor
struct SignInActions {
    /// The provider that is at work.
    let running: SignInProvider?
    /// Runs a step. When it ends with a login, the app takes it over.
    let run: (@escaping @MainActor () async -> TokenPair?) -> Void
    let start: (SignInProvider) -> Void
}

/// The whole sign-in: the first page and the questions behind it. It fills the screen on the first
/// start and a sheet everywhere else.
struct SignInHost: View {
    /// Nil on the first start of the app.
    let reason: SignInReason?
    /// Goes on without an account.
    let leave: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @State private var flow: SignInFlow
    @State private var providers: ProviderSignIn
    @State private var work: Task<Void, Never>?
    /// The login is taken over by the app. Nothing can be tapped any more.
    @State private var isDone = false

    init(api: OnvoAPI, reason: SignInReason?, leave: @escaping () -> Void) {
        self.reason = reason
        self.leave = leave
        _flow = State(initialValue: SignInFlow(auth: api.auth, vault: KeychainVault()))
        _providers = State(initialValue: ProviderSignIn(auth: api.auth))
    }

    var body: some View {
        NavigationStack(path: $flow.path) {
            WelcomePage(flow: flow, act: act, reason: reason, leave: leave)
                .navigationDestination(for: SignInStep.self) { step in
                    page(step).toolbar { toolbar(step) }
                }
        }
        .disabled(isDone)
        .interactiveDismissDisabled(isAnswering)
        .onAppear { flow.findWaiting() }
        // Somebody who closes the sheet is not signed in a moment later.
        .onDisappear { if !isDone { work?.cancel() } }
    }

    /// Typed answers are gone with the sheet, so one careless swipe must not close it.
    private var isAnswering: Bool {
        isDone || flow.newcomer != nil || flow.path.contains { [.name, .newPassword, .recoverCode].contains($0) }
    }

    @ViewBuilder
    private func page(_ step: SignInStep) -> some View {
        switch step {
        case .identifier: IdentifierStep(flow: flow, act: act)
        case .password: PasswordStep(flow: flow, act: act)
        case .username: UsernameStep(flow: flow, act: act)
        case .name: NameStep(flow: flow)
        case .newPassword: NewPasswordStep(flow: flow, act: act)
        case .code: CodeStep(flow: flow, act: act)
        case .recover: RecoverStep(recovery: flow.recovery) {
            // The mail took a while, and the page may be gone.
            if flow.path.last == .recover { flow.path.append(.recoverCode) }
        }
        case .recoverCode:
            RecoverCodeStep(recovery: flow.recovery, startOver: { flow.path.removeLast() }, onDone: { _ in flow.recovered() })
        case .handle:
            if let newcomer = flow.newcomer { HandleStep(newcomer: newcomer, act: act) }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ step: SignInStep) -> some ToolbarContent {
        if let place = SignInStep.registration.firstIndex(of: step) {
            ToolbarItem(placement: .principal) {
                StepProgress(step: place + 1, count: SignInStep.registration.count)
            }
        }
        if reason != nil || step == .handle {
            ToolbarItem(placement: .topBarTrailing) {
                Button { close(step) } label: { Image(onvo: .close) }.accessibilityLabel(tr("common.close")).tint(OnvoColor.text)
            }
        }
    }

    /// Closing the question about the name keeps the name. The account is there already.
    private func close(_ step: SignInStep) {
        if step == .handle, let newcomer = flow.newcomer {
            perform { newcomer.session() }
        } else {
            leave()
        }
    }

    // MARK: Work

    private var act: SignInActions {
        SignInActions(running: providers.running, run: { perform($0) }, start: start)
    }

    private func perform(_ step: @escaping @MainActor () async -> TokenPair?) {
        guard !isDone, providers.running == nil, !flow.isBusy, flow.newcomer?.isBusy != true else { return }
        // A new account is the only login that ends at the code.
        let isNew = flow.path.last == .code
        work = Task {
            guard let pair = await step(), !Task.isCancelled else { return }
            await finish(pair, isNew: isNew)
        }
    }

    private func start(_ provider: SignInProvider) {
        guard !isDone, providers.running == nil, !flow.isBusy else { return }
        providers.running = provider
        work = Task {
            defer { providers.running = nil }
            do {
                guard let pair = try await providers.start(provider), !Task.isCancelled else { return }
                if let newcomer = await Newcomer.meet(pair) {
                    guard !Task.isCancelled else { return }
                    flow.newcomer = newcomer
                    flow.path.append(.handle)
                } else if !Task.isCancelled {
                    await finish(pair, isNew: false)
                }
            } catch let failure as ProviderFailure {
                if !Task.isCancelled { toasts.error(failure.message(provider)) }
            } catch {}
        }
    }

    private func finish(_ pair: TokenPair, isNew: Bool) async {
        isDone = true
        Haptics.play(.success)
        if isNew { toasts.success(tr("auth.step.code.done")) }
        // The sheet closes in the middle of this, which must not stop the rest.
        await Task { await app.signIn(with: pair) }.value
        isDone = false
    }
}
