import SwiftUI
import UIKit

/// Connects the AI that builds games: which one, its private machine, and the sign-in to one's
/// own account on the page of the provider.
struct BuilderSheet: View {
    let model: BuilderModel
    /// Closes the sheet as soon as the AI is connected, because an idea waits for it.
    let isIdeaWaiting: Bool
    @State private var showsAllWays = false
    @State private var asksToRemove = false
    @State private var typed: [String: String] = [:]
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    private var name: String { model.machine?.name ?? "" }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title)
            if model.stage == .failed, let problem = model.problem {
                ErrorState(problem) { Task { await model.load() } }.frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                        page
                        if let problem = model.problem { failure(problem) }
                        if canChange {
                            OnvoButton(tr(model.isChoosing ? "build.connect.keep" : "build.connect.other"), kind: .plain) {
                                model.isChoosing.toggle()
                            }
                            .disabled(model.isWorking)
                        }
                    }
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.bottom, OnvoSpacing.xl)
                    .readableWidth()
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .onvoAnimation(value: model.stage)
        .task(id: scenePhase) {
            // Signing in leads to another app. Coming back asks right away.
            guard scenePhase == .active else { return }
            await model.watch()
        }
        .onChange(of: model.stage) { typed = [:] }
        .onChange(of: model.isConnected) {
            guard model.isConnected else { return }
            Haptics.play(.success)
            app.toasts.success(tr("build.connect.with", ["name": name]))
            if isIdeaWaiting { dismiss() }
        }
        .onDisappear { model.isChoosing = false }
        .confirmationDialog(tr("build.connect.remove.title"), isPresented: $asksToRemove, titleVisibility: .visible) {
            Button(tr("build.connect.remove"), role: .destructive) {
                Task { if await model.remove() { await BuildDesk.of(app).load() } }
            }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: {
            Text(tr("build.connect.remove.body"))
        }
    }

    private var title: String {
        switch model.stage {
        case .loading, .failed, .choose: tr("build.connect.title")
        case .preparing: tr("build.connect.preparing.title")
        case .broken: tr("build.connect.broken.title")
        case .ways, .step: tr("build.connect.signIn", ["name": name])
        case .connected: tr("build.connect.row")
        }
    }

    private var canChange: Bool {
        guard let machine = model.machine, machine.state != .missing else { return false }
        return machine.agents.count > 1
    }

    @ViewBuilder
    private var page: some View {
        switch model.stage {
        case .loading, .failed: ProgressView().frame(maxWidth: .infinity, minHeight: 160)
        case .choose: choices
        case .preparing: preparing
        case .broken:
            lead("build.connect.broken.body")
            OnvoButton(tr("common.retry"), icon: .refresh, size: .large, fullWidth: true, isLoading: model.isWorking) {
                guard let agent = model.machine?.agent else { return }
                Task { await model.prepare(agent) }
            }
        case .ways: ways
        case .step: signIn
        case .connected: connected
        }
    }

    private func lead(_ key: String) -> some View {
        Text(tr(key)).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The machine

    @ViewBuilder
    private var choices: some View {
        lead("build.connect.body")
        GroupedSection(isRaised: true) {
            ForEach(model.machine?.agents ?? []) { agent in
                Button { Task { await model.prepare(agent.id) } } label: {
                    HStack(spacing: 0) {
                        AgentMark(mark: AgentSummary.Mark(label: agent.name), size: 40).padding(.leading, OnvoSpacing.lg)
                        OnvoRow(agent.name, detail: account(of: agent.id), accessory: model.machine?.agent == agent.id ? .check : .chevron)
                    }
                }
                .buttonStyle(.row)
            }
        }
        .disabled(model.isWorking)
    }

    private func account(of agent: String) -> String? {
        switch agent {
        case "codex": tr("build.connect.codex")
        case "claude-code": tr("build.connect.claude")
        default: nil
        }
    }

    @ViewBuilder
    private var preparing: some View {
        lead("build.connect.preparing.body")
        let steps = BuildMachine.Step.allCases
        let now = steps.firstIndex { $0 == model.machine?.step } ?? 0
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            ForEach(steps.indices, id: \.self) { index in
                HStack(spacing: OnvoSpacing.md) {
                    Group {
                        if index < now {
                            Icon(.check, size: 20).foregroundStyle(OnvoColor.accent)
                        } else if index == now {
                            ProgressView().controlSize(.small)
                        } else {
                            Circle().fill(OnvoColor.textTertiary).frame(width: 5, height: 5)
                        }
                    }
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                    Text(tr("build.connect.step." + steps[index].rawValue, ["name": name])).onvoFont(.callout)
                        .foregroundStyle(index > now ? OnvoColor.textSecondary : OnvoColor.text)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(index == now ? .isSelected : [])
            }
        }
    }

    // MARK: Signing in

    @ViewBuilder
    private var ways: some View {
        let all = model.signIn?.methods ?? []
        let shown = showsAllWays ? all : model.usualMethods
        lead("build.connect.private")
        GroupedSection(isRaised: true) {
            ForEach(shown) { method in
                ActionRow(label(of: method), accessory: .chevron) { Task { await model.begin(method) } }
            }
        }
        .disabled(model.isWorking)
        Hint(tr("build.connect.consent", ["company": company]), icon: .info)
        if shown.count < all.count {
            OnvoButton(tr("build.connect.more"), kind: .plain) { withOnvoAnimation { showsAllWays = true } }
        }
    }

    /// Who receives what is written in the build chats.
    private var company: String {
        switch model.machine?.agent {
        case "claude-code": "Anthropic"
        case "codex": "OpenAI"
        default: name
        }
    }

    /// The machine names its methods in English. These are the ones people meet.
    private func label(of method: BuildSignIn.Method) -> String {
        switch (model.machine?.agent, method.id) {
        case ("claude-code", "login"): tr("build.connect.way.claude")
        case ("codex", "loginDevice"): tr("build.connect.way.chatgpt")
        case ("claude-code", "apiKey"): tr("build.connect.way.anthropicKey")
        case ("codex", "apiKey"): tr("build.connect.way.openaiKey")
        default: method.label
        }
    }

    @ViewBuilder
    private var signIn: some View {
        if let page = model.step?.page {
            lead(model.step?.code == nil ? "build.connect.page.paste" : "build.connect.page.code")
            if let code = model.step?.code { codeCard(code) }
            OnvoButton(tr("build.connect.page.open"), icon: .arrowUpRight, size: .large, fullWidth: true) { openURL(page) }
        }
        if model.step?.status == .pending {
            HStack(spacing: OnvoSpacing.sm) {
                ProgressView().controlSize(.small)
                Text(tr("build.connect.waiting")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        if !model.fields.isEmpty {
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                ForEach(model.fields) { input(for: $0) }
                // One button stands out. With a page to open first, it is that one.
                OnvoButton(tr("build.connect.continue"), kind: model.step?.page == nil ? .primary : .secondary, size: .large,
                           fullWidth: true, isLoading: model.isWorking, action: submit)
                    .disabled(model.answers(typed) == nil)
            }
        }
        OnvoButton(tr("build.connect.back"), kind: .plain) { model.back() }.disabled(model.isWorking)
    }

    private func codeCard(_ code: String) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            Text(verbatim: code).onvoFont(.title2).monospaced().foregroundStyle(OnvoColor.text).textSelection(.enabled)
                .environment(\.layoutDirection, .leftToRight)
                .frame(maxWidth: .infinity, alignment: .leading)
            IconButton(.copy, label: tr("build.connect.copyCode"), surface: .fill) {
                UIPasteboard.general.string = code
                Haptics.play(.success)
                app.toasts.success(tr("build.connect.codeCopied"))
            }
        }
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: true)
    }

    @ViewBuilder
    private func input(for field: BuildSignIn.Field) -> some View {
        let text = Binding(get: { typed[field.key] ?? field.options?.first?.value ?? "" }, set: { typed[field.key] = $0 })
        if let options = field.options, !options.isEmpty {
            GroupedSection(isRaised: true) {
                OnvoRow(field.label, detail: field.help) {
                    Picker(field.label, selection: text) {
                        ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
                    }
                    .labelsHidden()
                }
            }
        } else {
            OnvoTextField(field.label, text: text, prompt: field.placeholder ?? "", hint: field.help, isSecure: field.isSecret, isLatin: true)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .onSubmit(submit)
        }
    }

    private func submit() {
        guard !model.isWorking, let answers = model.answers(typed) else { return }
        Task { if await model.submit(answers) { typed = [:] } }
    }

    // MARK: Connected

    @ViewBuilder
    private var connected: some View {
        HStack(spacing: OnvoSpacing.md) {
            AgentMark(mark: AgentSummary.Mark(label: name))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                Text(tr("build.connect.signedIn")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        lead("build.connect.sleeps")
        GroupedSection(isRaised: true) {
            ActionRow(tr("build.connect.signOut"), accessory: .none) { Task { await model.signOut() } }
            ActionRow(tr("build.connect.remove"), isDestructive: true, accessory: .none) { asksToRemove = true }
        }
        .disabled(model.isWorking)
    }

    // MARK: Problems

    @ViewBuilder
    private func failure(_ problem: APIError) -> some View {
        if problem.httpStatus == 422 {
            VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
                Hint(tr("build.connect.refused"), icon: .alert, tone: .danger)
                // The reason comes from the provider, in the words of the provider.
                Hint(problem.message)
            }
        } else {
            Hint(FailureText(problem, isOnline: NetworkStatus.shared.isOnline).short, icon: .alert, tone: .danger)
        }
    }
}
