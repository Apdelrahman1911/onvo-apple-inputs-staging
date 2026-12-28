import SwiftUI

/// Connecting an agent: choose the access, take one message along, wait. Part of the page
/// while there are no agents, and a sheet of its own for one more.
struct ConnectPanel: View {
    let games: AgentGames
    @State private var choice = AgentChoice()
    @State private var agentType: AgentType?
    @State private var problem: AgentProblem?
    @State private var working: Way?
    @State private var showsMCP = false
    @Environment(SettingsStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.isOnSheet) private var isOnSheet

    private enum Way { case copy, share }

    init(games: AgentGames) { self.games = games }

    private var board: AgentBoard { store.agents }
    private var hasLink: Bool { board.replacement != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            if hasLink {
                WaitingLink(problem: $problem)
            } else {
                if board.ending == .expired {
                    InfoNote(tr("agents.connect.expiredTitle") + ". " + tr("agents.connect.expiredText"), icon: .clock, tone: .warning)
                } else {
                    Text(tr("agents.connect.text")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
                AgentTypePicker(selection: $agentType).disabled(working != nil)
                AccessPicker(choice: $choice, games: games)
            }
            handOver
            if !hasLink {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    note("agents.connect.private", .lock)
                    note("agents.connect.computer", .computer)
                }
                GroupedSection(isRaised: isOnSheet) {
                    ActionRow(tr("agents.connect.mcp"), detail: board.appUntil == nil ? nil : tr("agents.mcp.waiting"), icon: .plug,
                              accessory: board.appUntil == nil ? .chevron : .loading) { showsMCP = true }
                }
            }
        }
        .onvoAnimation(value: hasLink)
        .onChange(of: choice) { problem = nil }
        .sheet(isPresented: $showsMCP) { AgentAppSheet() }
    }

    private var handOver: some View {
        VStack(spacing: OnvoSpacing.md) {
            if let problem { Hint(tr(problem.textKey), icon: .alert, tone: .danger).frame(maxWidth: .infinity, alignment: .leading) }
            if hasLink {
                Hint(tr("agents.connect.replaceHint"), icon: .info).frame(maxWidth: .infinity, alignment: .leading)
            }
            OnvoButton(tr(hasLink ? "agents.connect.copyNew" : "agents.connect.copy"), icon: .copy, size: .large, fullWidth: true, isLoading: working == .copy) { hand(.copy) }
            OnvoButton(tr("agents.connect.share"), icon: .share, kind: .secondary, size: .large, fullWidth: true,
                       isLoading: working == .share) { hand(.share) }
        }
        .disabled(working != nil || consent == nil)
    }

    private func note(_ key: String, _ icon: OnvoIcon) -> some View {
        HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            Icon(icon, size: 18).padding(.top, 1)
            Text(tr(key)).onvoFont(.meta).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(OnvoColor.textSecondary)
        .accessibilityElement(children: .combine)
    }

    /// A waiting link keeps the access it was made with.
    private var consent: AgentConsent? { board.replacement?.consent ?? choice.consent(board.catalog.value) }

    private func hand(_ way: Way) {
        guard working == nil, let consent else { return }
        guard NetworkStatus.shared.isOnline else { return problem = .offline }
        let source = board
        let previous = source.replacement?.id
        let needsCheck = source.request == nil
        working = way
        problem = nil
        Task {
            defer { working = nil }
            if needsCheck, case .full = consent, await !OwnerCheck.confirm() { return }
            // The request may have been used or the account may have changed during confirmation.
            guard source === board, previous == source.replacement?.id else { return }
            do {
                let message = try await source.makeMessage(consent, agentType: agentType)
                guard source === board, source.request?.id == message.link else { return }
                if let previous { AgentClipboard.clear(previous) }
                switch way {
                case .copy:
                    AgentClipboard.copy(message)
                    toasts.success(tr(previous == nil ? "agents.connect.sentTitle" : "agents.connect.copiedAgain"))
                case .share:
                    CardShare.openSystemSheet([message.text])
                }
            } catch is CancellationError {
                return
            } catch {
                guard source === board else { return }
                problem = AgentText.problem(error, replacing: previous != nil)
            }
            if let problem { UIAccessibility.post(notification: .announcement, argument: tr(problem.textKey)) }
        }
    }
}

struct AgentTypePicker: View {
    @Binding var selection: AgentType?

    var body: some View {
        ChipBar(selection: $selection, choices: AgentType.allCases.map { type in
            Choice<AgentType?>(type, tr("agents.type." + type.rawValue))
        }, label: tr("agents.type.title"))
        .padding(.horizontal, -OnvoSpacing.page)
    }
}

/// A link that waits for its agent.
private struct WaitingLink: View {
    @Binding var problem: AgentProblem?
    @State private var asksToCancel = false
    @State private var isCanceling = false
    @Environment(SettingsStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.isOnSheet) private var isOnSheet

    private var board: AgentBoard { store.agents }
    private var until: Date? { board.replacement?.until }

    var body: some View {
        let isInHand = board.request != nil
        Card(isRaised: isOnSheet) {
            VStack(spacing: OnvoSpacing.md) {
                WaitingArt()
                Text(tr(isInHand ? "agents.connect.sentTitle" : "agents.entry.waiting"))
                    .onvoFont(.title2)
                    .foregroundStyle(OnvoColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text(tr(isInHand ? "agents.connect.sentText" : "agents.connect.waitingText"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
                if let until {
                    // Counts without a request every second.
                    TimelineView(.periodic(from: .now, by: 1)) { now in
                        Text(tr("agents.connect.expiresIn", ["time": AuthRules.clock(max(0, Int(until.timeIntervalSince(now.date))))]))
                            .onvoFont(.meta, weight: .semibold)
                            .foregroundStyle(OnvoColor.accent)
                            .monospacedDigit()
                    }
                    .accessibilityAddTraits(.updatesFrequently)
                }
                OnvoButton(tr("agents.connect.cancelLink"), kind: .plain, isLoading: isCanceling) { asksToCancel = true }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        }
        .alert(tr("agents.end.cancelTitle"), isPresented: $asksToCancel) {
            Button(tr("agents.connect.cancelLink"), role: .destructive, action: cancel)
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("agents.end.cancelText")) }
    }

    private func cancel() {
        guard let link = board.replacement?.id else { return }
        isCanceling = true
        Task {
            defer { isCanceling = false }
            do {
                try await board.cancelLink(link)
                toasts.success(tr("agents.end.canceled"))
            } catch {
                problem = AgentText.problem(error, replacing: true)
            }
        }
    }
}

/// Two ends that look for each other: ONVO on one side, the agent on the other.
private struct WaitingArt: View {
    @State private var isAway = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            tile(.user)
            ForEach(0..<3, id: \.self) { dot in
                Circle()
                    .fill(OnvoColor.accent)
                    .frame(width: 6, height: 6)
                    .opacity(isAway || reduceMotion ? 1 : 0.25)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.7).repeatForever().delay(Double(dot) * 0.22), value: isAway)
            }
            tile(.agent)
        }
        .padding(.vertical, OnvoSpacing.sm)
        .onAppear { isAway = true }
        .accessibilityHidden(true)
    }

    private enum End { case user, agent }

    private func tile(_ end: End) -> some View {
        Icon(end == .user ? .link : .bot, size: 28)
            .dynamicTypeSize(.large)
            .foregroundStyle(end == .user ? OnvoColor.onAction : OnvoColor.text)
            .frame(width: 60, height: 60)
            .background(end == .user ? OnvoColor.action : OnvoColor.fill, in: RoundedRectangle.onvo(18))
    }
}

/// One more agent.
struct ConnectSheet: View {
    let games: AgentGames
    @Environment(SettingsStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    init(games: AgentGames) { self.games = games }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("agents.connect.another"))
            ScrollView {
                ConnectPanel(games: games).padding(OnvoSpacing.page).readableWidth()
            }
        }
        .environment(\.isOnSheet, true)
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .onChange(of: store.agents.arrivals) { dismiss() }
    }
}

/// For apps that connect through an address and ask for approval by themselves.
struct AgentAppSheet: View {
    @State private var isCopied = false
    @State private var showsGuide = false
    @Environment(SettingsStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var address: URL { OnvoConfig.apiBaseURL.appendingPathComponent("mcp") }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("agents.mcp.title"))
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                    Text(tr("agents.mcp.text")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                    AddressField(url: address)
                    OnvoButton(tr(isCopied ? "agents.brief.copied" : "agents.mcp.copy"), icon: isCopied ? .check : .copy, size: .large,
                               fullWidth: true, action: copy)
                    if store.agents.appUntil != nil { waiting }
                    InfoNote(tr("agents.mcp.after") + " " + tr("agents.mcp.browser"), icon: .info)
                    GroupedSection(isRaised: true) {
                        ActionRow(tr("agents.mcp.guide"), icon: .book, accessory: .chevron) { showsGuide = true }
                    }
                }
                .padding(OnvoSpacing.page)
                .readableWidth()
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .onvoAnimation(value: store.agents.appUntil)
        .sheet(isPresented: $showsGuide) { SafariView(url: OnvoConfig.webBaseURL.appendingPathComponent("docs/mcp")).ignoresSafeArea() }
        .onChange(of: store.agents.arrivals) { dismiss() }
    }

    private var waiting: some View {
        HStack(spacing: OnvoSpacing.md) {
            ProgressView()
            Text(tr("agents.mcp.waiting")).onvoFont(.callout).foregroundStyle(OnvoColor.text)
        }
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }

    private func copy() {
        UIPasteboard.general.string = address.absoluteString
        Haptics.play(.success)
        isCopied = true
        store.agents.expectApp()
    }
}

#if DEBUG
#Preview("Connect by address") { AgentAppSheet().previewsApp() }
#endif
