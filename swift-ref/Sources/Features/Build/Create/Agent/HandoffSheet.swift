import SwiftUI

/// Hands a game to an AI agent of one's own. A connected agent gets the instructions. Everybody else
/// gets one message that also connects their agent, for this game only.
struct HandoffSheet: View {
    @State private var model: HandoffModel
    @State private var hasCopied = false
    @State private var showsText = false
    /// The agent got the brief together with its link, so there is nothing left to send.
    @State private var hasBrief = false
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(_ briefing: AgentBriefing, api: OnvoAPI) {
        _model = State(initialValue: HandoffModel(briefing: briefing, api: api))
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr(isConnected && !hasBrief ? "agents.brief.title" : "agents.connect.title"))
            switch model.state {
            case .loading: loading
            case .failed(let error): ErrorState(error) { Task { await model.load() } }.frame(maxHeight: .infinity)
            default: page
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .onvoAnimation(value: stage)
        .onvoAnimation(value: model.arrived)
        .onChange(of: ObjectIdentifier(app.session.settings.agents)) { dismiss() }
        .onChange(of: model.request?.id) { previous, _ in
            if let previous { AgentClipboard.clear(previous) }
        }
        .task { await model.load() }
        .task(id: scenePhase) {
            // Copying leads to another app. Coming back asks right away.
            guard scenePhase == .active else { return }
            await model.watch()
        }
        .onChange(of: model.arrived) {
            guard let arrivedTitle else { return }
            Haptics.play(.success)
            AccessibilityNotification.Announcement(arrivedTitle).post()
        }
        .onChange(of: stage) { old, new in
            if new != .waiting { hasCopied = false }
            if new == .connected, old == .waiting {
                hasBrief = model.briefDelivered
                Haptics.play(.success)
                app.toasts.success(tr("agents.entry.connected"))
            }
        }
    }

    private var arrivedTitle: String? { model.arrived.map { tr("studio.agent.arrived.title", ["version": $0]) } }

    private enum Stage { case loading, start, waiting, expired, connected }
    private var stage: Stage {
        switch model.state {
        case .loading, .failed: .loading
        case .ready: .start
        case .waiting: .waiting
        case .expired: .expired
        case .connected: .connected
        }
    }
    private var isConnected: Bool { stage == .connected }

    // MARK: Page

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                HandoffArt(isConnected: isConnected, isWaiting: stage == .waiting)
                lead
                if stage == .start || stage == .expired {
                    AgentTypePicker(selection: $model.agentType).disabled(model.isWorking)
                }
                if let problem = model.problem { Hint(tr(problem), icon: .alert, tone: .danger).transition(.opacity) }
                preview
                if !isConnected { notes }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.bottom, OnvoSpacing.xl)
            .readableWidth()
        }
        .bottomActionBar { actions }
    }

    private var lead: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(arrivedTitle ?? tr(leadTitle)).onvoFont(.title).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
            Text(tr(model.arrived == nil ? leadText : "studio.agent.arrived.note")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            if case .waiting(let end) = model.state {
                // The page stays correct without a request every second.
                TimelineView(.periodic(from: .now, by: 1)) { now in
                    Hint(tr("agents.connect.expiresIn", ["time": Self.countdown(from: now.date, to: end)]), icon: .clock)
                        .monospacedDigit()
                }
                .padding(.top, 4)
                Hint(tr("agents.connect.replaceHint"), icon: .info)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var leadTitle: String {
        switch stage {
        case .connected: "agents.entry.connected"
        case .waiting: hasCopied ? "agents.connect.sentTitle" : "agents.entry.waiting"
        case .expired: "agents.connect.expiredTitle"
        case .start, .loading: "agents.access.game"
        }
    }

    private var leadText: String {
        switch stage {
        case .connected: hasBrief ? "studio.agent.connected.note" : "agents.brief.text"
        case .waiting: hasCopied ? "agents.connect.sentText" : "agents.connect.waitingText"
        case .expired: "agents.connect.expiredText"
        case .start, .loading: model.hasOtherAgent ? "agents.brief.needsBuilder" : "agents.connect.text"
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withOnvoAnimation { showsText.toggle() } } label: {
                OnvoRow(tr("agents.brief.preview"), icon: .text, accessory: .none) {
                    Icon(.chevronDown, size: 18).foregroundStyle(OnvoColor.textTertiary).rotationEffect(.degrees(showsText ? 180 : 0))
                }
            }
            .buttonStyle(.row)
            if showsText {
                Text(verbatim: model.instructions)
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .bottom], OnvoSpacing.lg)
                    .transition(.opacity)
            }
        }
        .cardSurface(isRaised: true)
        .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Hint(tr("agents.access.gameText"), icon: .hammer)
            Hint(tr("agents.connect.computer"), icon: .computer)
            Hint(tr("agents.connect.private"), icon: .lock)
            if stage == .waiting {
                OnvoButton(tr("agents.connect.cancelLink"), kind: .destructive, size: .small) {
                    await model.cancelLink()
                    hasCopied = false
                }
                .padding(.top, 4)
            }
        }
    }

    private var loading: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            SkeletonBox(radius: OnvoRadius.card).frame(height: 140)
            SkeletonText(lines: 3)
            SkeletonBox(radius: OnvoRadius.card).frame(height: 56)
            Spacer()
        }
        .padding(.horizontal, OnvoSpacing.page)
        .readableWidth()
        .skeleton()
    }

    // MARK: Actions

    @ViewBuilder
    private var actions: some View {
        if model.arrived != nil {
            OnvoButton(tr("studio.agent.arrived.open"), icon: .games, kind: .glassAction, size: .large, fullWidth: true) {
                dismiss()
            }
        } else if hasBrief {
            OnvoButton(tr("common.done"), kind: .glassAction, size: .large, fullWidth: true) { dismiss() }
        } else {
            handOver
        }
    }

    @ViewBuilder
    private var handOver: some View {
        OnvoButton(tr(copyTitle), icon: hasCopied && isConnected ? .check : .copy, kind: .glassAction, size: .large, fullWidth: true) { await copy() }
        IconButton(.share, label: tr(isConnected ? "studio.brief.share" : "agents.connect.share"), surface: .glass, size: 52) {
            Task { await share() }
        }
        .disabled(model.isWorking)
    }

    private var copyTitle: String {
        if stage == .waiting { return "agents.connect.copyNew" }
        if hasCopied, isConnected { return "agents.brief.copied" }
        return isConnected ? "agents.brief.copy" : "agents.connect.copy"
    }

    private func copy() async {
        if isConnected {
            UIPasteboard.general.string = model.instructions
            Haptics.play(.success)
        } else {
            let source = app.session.settings.agents
            guard let message = await model.message(), source === app.session.settings.agents else { return }
            AgentClipboard.copy(message)
        }
        AccessibilityNotification.Announcement(tr("agents.brief.copied")).post()
        withOnvoAnimation(OnvoMotion.control) { hasCopied = true }
        guard isConnected else { return }
        // Not awaited, because the button counts as busy until this function ends.
        Task {
            try? await Task.sleep(for: .seconds(4))
            withOnvoAnimation(OnvoMotion.control) { hasCopied = false }
        }
    }

    private func share() async {
        let text: String
        if isConnected {
            text = model.instructions
        } else {
            let source = app.session.settings.agents
            guard let message = await model.message(), source === app.session.settings.agents else { return }
            hasCopied = false
            text = message.text
        }
        CardShare.openSystemSheet([text])
    }

    static func countdown(from now: Date, to end: Date) -> String {
        let seconds = max(0, Int(end.timeIntervalSince(now).rounded(.up)))
        return OnvoFormat.leftToRight("\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)")
    }
}

/// The phone and the agent, with a line between them that lights up once they are connected.
private struct HandoffArt: View {
    let isConnected: Bool
    let isWaiting: Bool

    var body: some View {
        HStack(spacing: 0) {
            mark(.games, isLit: true)
            line
            mark(.bot, isLit: isConnected)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, OnvoSpacing.xl)
        .background {
            RadialGradient(colors: [OnvoColor.brandGlow, .clear], center: .center, startRadius: 0, endRadius: 190)
                .opacity(isConnected ? 1 : 0.5)
        }
        .background(OnvoColor.card)
        .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
        .onvoAnimation(value: isConnected)
        .accessibilityHidden(true)
    }

    private func mark(_ icon: OnvoIcon, isLit: Bool) -> some View {
        Icon(icon, size: 30)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(isLit ? OnvoColor.onAction : OnvoColor.text)
            .frame(width: 68, height: 68)
            .background(isLit ? OnvoColor.action : OnvoColor.fillPressed, in: RoundedRectangle.onvo(OnvoRadius.xxl))
    }

    private var line: some View {
        HStack(spacing: 7) {
            ForEach(0..<5, id: \.self) { _ in
                Circle().fill(isConnected ? OnvoColor.accent : OnvoColor.textTertiary).frame(width: 5, height: 5)
            }
        }
        .opacity(isWaiting || isConnected ? 1 : 0.5)
        .padding(.horizontal, OnvoSpacing.lg)
    }
}
