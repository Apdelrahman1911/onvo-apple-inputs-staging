import SwiftUI

/// The daily hours of one kind, with adding and removing. Used for quiet hours and for the
/// automatic archive.
struct ScheduleSection: View {
    let kind: DailySchedule.Kind
    let title: String
    let text: String
    @State private var list: ScheduleList?
    @State private var isAdding = false
    @Environment(AppModel.self) private var app
    @Environment(ToastCenter.self) private var toasts
    private var settings = SettingsActions()

    init(_ kind: DailySchedule.Kind, title: String, text: String) {
        self.kind = kind
        self.title = title
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Text(text)
                .onvoFont(.callout)
                .foregroundStyle(OnvoColor.textSecondary)
                .padding(.horizontal, OnvoSpacing.xs)
            GroupedSection(title, footer: tr("settings.hours.local")) { rows }
                .onvoAnimation(value: list?.rows.map(\.id))
        }
        .task { await load() }
        .sheet(isPresented: $isAdding) { if let list { ScheduleEditor(list: list) } }
    }

    @ViewBuilder
    private var rows: some View {
        if let list, list.state.value != nil {
            if list.rows.isEmpty {
                Text(tr("settings.hours.empty"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .padding(.horizontal, OnvoSpacing.lg)
                    .padding(.vertical, OnvoSpacing.md)
            }
            ForEach(list.rows, id: \.id) { row(id: $0.id, hours: $0.hours) }
            ActionRow(tr("hours.add"), icon: .plus) { if settings.isOnline() { isAdding = true } }
        } else if list?.state.error != nil {
            ActionRow(tr("settings.hours.error"), detail: tr("dm.retry"), icon: .refresh) { Task { await load() } }
        } else {
            HStack {
                SkeletonLine(width: 170)
                Spacer(minLength: 0)
            }
            .padding(OnvoSpacing.lg)
            .skeleton()
            .accessibilityLabel(tr("settings.home.loading"))
        }
    }

    private func row(id: String, hours: ScheduleList.Hours) -> some View {
        HStack(spacing: 0) {
            OnvoRow(Self.words(hours), detail: hours.endsNextDay ? tr("hours.next") : nil, icon: kind == .quiet ? .moon : .archive)
                .accessibilityElement(children: .combine)
            IconButton(.trash, label: tr("hours.remove") + ", " + Self.words(hours)) { remove(id: id, hours: hours) }
                .padding(.trailing, OnvoSpacing.sm)
        }
        .transition(.opacity)
    }

    static func words(_ hours: ScheduleList.Hours) -> String {
        func time(_ clock: ClockTime) -> String { OnvoFormat.time(clock.today) }
        return tr("settings.hours.range", ["start": time(hours.start), "end": time(hours.end)])
    }

    private func load() async {
        let list = list ?? ScheduleList(kind, api: app.api)
        self.list = list
        await list.load()
    }

    private func remove(id: String, hours: ScheduleList.Hours) {
        guard let list else { return }
        Task {
            guard await settings.run({ try await list.remove(id: id) }) else { return }
            toasts.success(tr("settings.hours.removed"), action: Toast.Action(title: tr("settings.hours.undo")) {
                settings.save { if list.problem(hours) == nil { try await list.add(hours) } }
            })
        }
    }
}

extension ClockTime {
    /// This time on a day without a change of the clocks in the way. Only for showing and picking.
    var today: Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Self.day) ?? Self.day
    }

    init(showing date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        self.init(minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    private static let day = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 12)) ?? Date()
}

/// Two times and a button.
private struct ScheduleEditor: View {
    let list: ScheduleList
    @State private var hours = ScheduleList.Hours.suggested
    @State private var problem: String?
    @State private var isSaving = false
    @Environment(\.dismiss) private var dismiss
    private var settings = SettingsActions()

    init(list: ScheduleList) { self.list = list }

    var body: some View {
        SettingsEditor(tr("hours.add"), canSave: true, isSaving: isSaving, save: save) {
            GroupedSection(footer: hours.endsNextDay ? tr("hours.next") : nil, isRaised: true) {
                picker("hours.start", \.start)
                picker("hours.end", \.end)
            }
            if let problem { Hint(problem, icon: .alert, tone: .danger) }
        }
        .onChange(of: hours) { problem = nil }
        .onChange(of: problem) { _, problem in
            if let problem { UIAccessibility.post(notification: .announcement, argument: problem) }
        }
    }

    private func picker(_ key: String, _ time: WritableKeyPath<ScheduleList.Hours, ClockTime>) -> some View {
        DatePicker(selection: Binding { hours[keyPath: time].today } set: { hours[keyPath: time] = ClockTime(showing: $0) },
                   displayedComponents: .hourAndMinute) {
            Text(tr(key)).onvoFont(.callout).foregroundStyle(OnvoColor.text)
        }
        .tint(OnvoColor.text)
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, OnvoSpacing.sm)
        .frame(minHeight: 52)
    }

    private func save() {
        switch list.problem(hours) {
        case .same: problem = tr("settings.hours.same")
        case .duplicate: problem = tr("settings.hours.duplicate")
        case nil:
            guard !isSaving, settings.isOnline() else { return }
            isSaving = true
            Task {
                defer { isSaving = false }
                do {
                    try await list.add(hours)
                    Haptics.play(.success)
                    dismiss()
                } catch {
                    problem = SettingsActions.text(for: error, otherwise: "settings.hours.saveError")
                }
            }
        }
    }
}
