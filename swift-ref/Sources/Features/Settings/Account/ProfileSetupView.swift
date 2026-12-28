import SwiftUI

/// The same form opens after sign-in and from Personal details.
struct ProfileSetupView: View {
    let accountID: String
    let isPrompt: Bool

    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var store
    @Environment(Relationships.self) private var people
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PersonalDetails?
    @State private var choosingCountry = false
    @State private var choosingDate = false
    @State private var saving = false
    @State private var error: String?
    @State private var height: CGFloat = 430

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr(isPrompt ? "setup.title" : "settings.security.personal"), showsClose: isPrompt || !saving)
            ScrollView {
                VStack(spacing: OnvoSpacing.xl) {
                    if let details = Binding($draft) { fields(details) }
                    if let error {
                        InfoNote(error, icon: .alert, tone: .danger)
                        if draft == nil { OnvoButton(tr("common.retry"), task: load) }
                    } else if draft == nil {
                        ProgressView()
                    }
                    if let draft {
                        OnvoButton(tr(isPrompt ? "setup.continue" : "setup.save"), size: .large, fullWidth: true,
                                   isLoading: saving) { save(draft) }
                            .disabled(draft.update == nil || saving)
                    }
                    if isPrompt { OnvoButton(tr("alerts.push.later"), kind: .plain) { dismiss() }.disabled(saving).padding(.top, -OnvoSpacing.md) }
                }
                .padding(OnvoSpacing.lg)
                .frame(maxWidth: 520)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background((isPrompt ? OnvoColor.sheet : OnvoColor.canvas).ignoresSafeArea())
        .interactiveDismissDisabled(!isPrompt && saving)
        // A question that can wait is as small as its answers.
        .presentationDetents(isPrompt ? [.height(height + 64)] : [.large])
        .presentationDragIndicator(isPrompt ? .visible : .automatic)
        .sheet(isPresented: $choosingCountry) {
            CountryPicker(selected: draft?.country) { draft?.country = $0; return true }
        }
        .sheet(isPresented: $choosingDate) {
            if let details = Binding($draft) { BirthDatePicker(details: details) }
        }
        .task(id: accountID) { await load() }
    }

    @ViewBuilder private func fields(_ details: Binding<PersonalDetails>) -> some View {
        GroupedSection(footer: tr("setup.birthHint"), isRaised: isPrompt) {
            let date = details.wrappedValue.birthDate.map { OnvoFormat.date($0, timeZone: PersonalDetails.calendar.timeZone) }
            ActionRow(tr("setup.birthDate"), icon: .calendar, value: date ?? tr("setup.choose"),
                      accessory: .chevron) { choosingDate = true }
        }
        .disabled(saving)
        GroupedSection(isRaised: isPrompt) {
            Menu {
                Picker(tr("settings.account.gender"), selection: details.gender) {
                    if details.wrappedValue.gender == nil {
                        Text(tr("setup.choose")).tag(nil as String?).disabled(true)
                    }
                    Text(tr("settings.account.genderMale")).tag("male" as String?)
                    Text(tr("settings.account.genderFemale")).tag("female" as String?)
                }
            } label: {
                OnvoRow(tr("settings.account.gender"), icon: .person, value: genderName(details.wrappedValue.gender),
                        accessory: .chevron)
            }
            .buttonStyle(.row)
            ToggleRow(tr("setup.showGender"), isOn: details.showGender)
        }
        .disabled(saving)
        GroupedSection(isRaised: isPrompt) {
            let country = details.wrappedValue.country.flatMap { OnvoCountry.byCode[$0] }
            ActionRow(tr("settings.account.country"), icon: .globe, value: country?.name() ?? tr("setup.choose"),
                      accessory: .chevron) { choosingCountry = true }
            ToggleRow(tr("editProfile.display.country"), isOn: details.showCountry)
        }
        .disabled(saving)
    }

    private func genderName(_ value: String?) -> String {
        guard let value else { return tr("setup.choose") }
        return tr(value == "male" ? "settings.account.genderMale" : "settings.account.genderFemale")
    }

    private func load() async {
        error = nil
        guard let user = await store.loadPersonalDetails(), user.id == accountID else {
            error = tr("toast.networkError")
            return
        }
        draft = PersonalDetails(user)
        // The user may already have completed setup on another device.
        if isPrompt, !user.profileSetupRequired, draft?.update != nil {
            dismiss()
            await app.refreshStatus()
        }
    }

    private func save(_ details: PersonalDetails) {
        guard !saving, app.status?.user.id == accountID else { return }
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await store.setPersonalDetails(details)
                guard var status = app.status, status.user.id == accountID else { return }
                status.user.profileSetupRequired = false
                app.show(status)
                people.ownProfileChanged()
                dismiss()
                await app.refreshStatus()
            } catch {
                self.error = (error as? APIError)?.httpStatus == 422 ? tr("setup.rejected") : tr("settings.save.error")
            }
        }
    }
}

private struct BirthDatePicker: View {
    @Binding var details: PersonalDetails
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Date?

    var body: some View {
        let selection = Binding(get: { picked ?? details.birthDate ?? details.dates.upperBound }, set: { picked = $0 })
        VStack {
            SheetHeader(tr("setup.birthDate"))
            DatePicker(tr("setup.birthDate"), selection: selection, in: details.dates, displayedComponents: .date)
                .datePickerStyle(.wheel).labelsHidden()
                .environment(\.calendar, PersonalDetails.calendar)
                .environment(\.timeZone, PersonalDetails.calendar.timeZone)
            OnvoButton(tr("common.done"), fullWidth: true) {
                details.birthDate = PersonalDetails.calendar.startOfDay(for: selection.wrappedValue)
                dismiss()
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        .presentationDetents([.medium, .large])
    }
}
