import SwiftUI

/// The six digits from the mail. The last one sends them.
struct CodeStep: View {
    @Bindable var flow: SignInFlow
    let act: SignInActions
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        // The clock decides which page this is, so both live inside it.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = flow.hasExpired ? 0 : flow.secondsLeft(at: context.date)
            if left > 0 {
                entry(left: left, wait: flow.secondsToResend(at: context.date))
            } else {
                expired
            }
        }
    }

    private func entry(left: Int, wait: Int) -> some View {
        StepPage(title: tr("auth.verifyCode.title"), text: tr("auth.verifyCode.intro")) {
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                SentTo(account: flow.registration?.email ?? flow.email, change: tr("auth.verifyCode.differentEmail"), action: flow.useAnotherEmail)
                    .disabled(flow.isBusy)
                CodeField(code: $flow.code, length: SignInFlow.codeLength, error: flow.problem(.code)?.message) { _ in send() }
                    .disabled(flow.isBusy)
                    .privacySensitive()
                Text(tr("auth.step.code.validFor", ["time": AuthRules.clock(left)]))
                    .onvoFont(.meta)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.textSecondary)
                    .accessibilityAddTraits(.updatesFrequently)
                if flow.isBusy { Hint(tr("auth.verifyCode.submitPending")) }
                resend(wait: wait)
                Hint(tr("auth.step.code.spam"))
            }
        } actions: {
            // A full code that did not get through: the field sends every code only once.
            if flow.code.count == SignInFlow.codeLength, flow.problem(.code) != nil {
                OnvoButton(tr("dm.retry"), size: .large, fullWidth: true, action: send)
            } else if MailApp.canOpen {
                OnvoButton(tr("auth.step.code.openMail"), icon: .mail, kind: .secondary, size: .large, fullWidth: true, action: MailApp.open)
            }
        }
    }

    @ViewBuilder
    private func resend(wait: Int) -> some View {
        if wait > 0 || flow.isResending {
            Text(flow.isResending ? tr("auth.verifyCode.resendPending") : tr("auth.step.code.resendIn", ["time": AuthRules.clock(wait)]))
                .onvoFont(.label)
                .monospacedDigit()
                .foregroundStyle(OnvoColor.textTertiary)
                .frame(minHeight: OnvoSize.touch)
        } else {
            StepLink(title: tr("auth.verifyCode.resend")) {
                Task {
                    switch await flow.resend() {
                    case .sent: toasts.success(tr("auth.verifyCode.resent"))
                    case .failed(let problem): toasts.error(problem.message)
                    case nil: break
                    }
                }
            }
            .disabled(flow.isBusy)
        }
    }

    private var expired: some View {
        StepPage(title: tr("auth.verifyCode.title"), text: tr("auth.verifyCode.expired")) {
            StepLink(title: tr("auth.verifyCode.differentEmail"), action: flow.useAnotherEmail).disabled(flow.isBusy)
        } actions: {
            OnvoButton(tr("auth.resume.discard"), icon: .refresh, size: .large, fullWidth: true, isLoading: flow.isBusy) {
                act.run {
                    await flow.startAgain()
                    return nil
                }
            }
        }
        .sensoryFeedback(.warning, trigger: flow.hasExpired, condition: { $1 })
    }

    private func send() {
        act.run { await flow.confirm() }
    }
}

/// The system's Mail. Other mail apps have addresses of their own.
@MainActor
enum MailApp {
    private static let address = URL(string: "message://")!

    static var canOpen: Bool { UIApplication.shared.canOpenURL(address) }
    static func open() { UIApplication.shared.open(address) }
}
