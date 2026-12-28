import SwiftUI
import OnvoPlay

/// The fields of a new room, with the four that matter in front.
struct NewRoomFields: View {
    @Binding var form: NewRoomForm
    let benefits: RoomBenefits?
    let ownCountry: String?
    /// The room goes onto an invitation, which only takes public rooms.
    var isPublicOnly = false
    let showPlans: (MembershipFocus.Topic) -> Void

    @State private var isChoosingCountries = false
    /// The label above a field grows with the text.
    @ScaledMetric(relativeTo: .footnote) private var fieldLabel: CGFloat = 26
    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var settings

    private var seats: ClosedRange<Int> { form.draft.limits.seats }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            name
            players
            visibility
            joining
            options
        }
        .sheet(isPresented: $isChoosingCountries) {
            RoomCountryPicker(form: $form, ownCountry: ownCountry)
        }
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 6) {
            OnvoTextField(tr("rooms.setup.name"), text: Binding(get: { form.draft.name }, set: { form.rename($0) }),
                          error: form.hasName ? nil : tr("rooms.setup.name.empty"))
                .submitLabel(.done)
            // Counts what the service counts.
            if form.draft.name.apiLength > GameLimits.roomName - 12 {
                CharacterCount(form.draft.name.apiLength, limit: GameLimits.roomName).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var players: some View {
        HStack {
            label("rooms.setup.players")
            Spacer(minLength: OnvoSpacing.md)
            if seats.lowerBound == seats.upperBound {
                Text(verbatim: "\(form.draft.seats)").onvoFont(.headline).monospacedDigit().foregroundStyle(OnvoColor.text)
            } else {
                stepper
            }
        }
        .frame(minHeight: OnvoSize.touch)
    }

    private var stepper: some View {
        HStack(spacing: OnvoSpacing.xs) {
            step("−", by: -1)
            Text(verbatim: "\(form.draft.seats)")
                .onvoFont(.title2)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(form.draft.seats)))
                .foregroundStyle(OnvoColor.text)
                .frame(minWidth: 44)
            step("+", by: 1)
        }
        // Fewer stays on the left, like on a scale.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("rooms.setup.players"))
        .accessibilityValue(Text(verbatim: "\(form.draft.seats)"))
        .accessibilityAdjustableAction { change(by: $0 == .increment ? 1 : -1) }
    }

    private func step(_ sign: String, by amount: Int) -> some View {
        Button { change(by: amount) } label: {
            Text(verbatim: sign)
                .onvoFont(.title2)
                .foregroundStyle(OnvoColor.text)
                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                .background(OnvoColor.fill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .buttonRepeatBehavior(.enabled)
        .disabled(!seats.contains(form.draft.seats + amount))
        .opacity(seats.contains(form.draft.seats + amount) ? 1 : 0.42)
    }

    private func change(by amount: Int) {
        guard seats.contains(form.draft.seats + amount) else { return }
        Haptics.play(.select)
        withOnvoAnimation(OnvoMotion.control) { form.draft.seats += amount }
    }

    // MARK: Who gets in

    private var visibility: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            label("rooms.setup.visibility")
            VStack(spacing: 0) {
                ForEach(isPublicOnly ? [.listed] : RoomDraft.Visibility.allCases, id: \.self) { choice in
                    let isChosen = choice == form.draft.visibility
                    ActionRow(tr(form.titleKey(for: choice)), detail: isChosen ? tr(form.hintKey(for: choice)) : nil,
                              icon: icon(choice), accessory: isChosen ? .check : .none) {
                        Haptics.play(.select)
                        withOnvoAnimation(OnvoMotion.control) { form.draft.visibility = choice }
                    }
                }
            }
            .padding(.vertical, 6)
            .cardSurface(isRaised: true)
            if form.draft.visibility == .code { code.transition(.opacity) }
            if let shows = Binding($form.showsOnProfile), form.draft.visibility == .listed { PresenceOffer(isOn: shows).transition(.opacity) }
        }
        .task(id: form.draft.visibility) {
            guard form.draft.visibility == .listed, form.showsOnProfile == nil, !PresenceOffer.isDecided else { return }
            await settings.loadIfStale()
            // Without the settings nobody knows whether it is on already. The next room asks again.
            guard let user = settings.info.value?.user, !Task.isCancelled else { return }
            if !user.showRoom { withOnvoAnimation { form.showsOnProfile = true } }
        }
    }

        private func icon(_ choice: RoomDraft.Visibility) -> OnvoIcon {
        switch choice {
        case .link: .link
        case .listed: .globe
        case .code: .key
        }
    }

    private var code: some View {
        let isWrong = !form.draft.code.isEmpty && !form.hasCode
        return HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            OnvoTextField(tr("rooms.preview.code"), text: $form.draft.code, prompt: tr("rooms.setup.code.field"),
                          hint: tr("rooms.preview.code.rule"), error: isWrong ? tr("rooms.preview.code.rule") : nil, isLatin: true)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
            IconButton(.copy, label: tr("invite.code.copy"), surface: .fill, size: 52) {
                UIPasteboard.general.string = form.draft.code
                app.toasts.success(tr("invite.code.copied"))
            }
            .disabled(!form.hasCode)
            // Next to the box, below its label.
            .padding(.top, fieldLabel)
        }
    }

    private var joining: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            label("rooms.setup.joining")
            SegmentedPills(selection: $form.draft.approval, choices: [
                Choice(false, tr("rooms.setup.joining.now")), Choice(true, tr("rooms.setup.joining.approval")),
            ], fullWidth: true, label: tr("rooms.setup.joining"))
        }
    }

    // MARK: More

    @ViewBuilder
    private var options: some View {
        GroupedSection(tr("rooms.setup.access"), isRaised: true) {
            ActionRow(tr("rooms.setup.countries"), icon: .globe, value: countries, accessory: .chevron) { isChoosingCountries = true }
        }
        GroupedSection(tr("rooms.setup.identity"), isRaised: true) {
            ToggleRow(tr("rooms.setup.anonymous"), detail: tr("rooms.setup.anonymous.hint"), icon: .incognito, isOn: $form.draft.anonymous)
            if form.draft.limits.allowsGuests {
                ToggleRow(tr("rooms.setup.guests"), detail: tr("rooms.setup.guests.hint"), icon: .people, isOn: $form.draft.guests)
            }
        }
        if form.draft.anonymous {
            NicknameField(text: Binding(get: { form.draft.nickname ?? "" }, set: { form.draft.nickname = $0 }),
                          error: form.draft.isNicknameValid ? nil : tr("player.error.invalid_guest_name"))
                .transition(.opacity)
        }
        GroupedSection(tr("rooms.setup.communication"), isRaised: true) {
            ToggleRow(tr("rooms.setup.chat"), detail: tr("rooms.setup.chat.hint"), icon: .chat, isOn: $form.draft.chat)
            if benefits?.voiceIncluded == false {
                ActionRow(tr("rooms.setup.voice"), detail: tr("rooms.setup.voice.plus"), icon: .lock, accessory: .chevron) {
                    showPlans(.voice)
                }
            } else if benefits != nil {
                ToggleRow(tr("rooms.setup.voice"), detail: tr("rooms.setup.voice.hint"), icon: .mic, isOn: $form.draft.voice)
            }
            ToggleRow(tr("rooms.setup.direct"), detail: tr("rooms.setup.direct.hint"), icon: .mail, isOn: $form.draft.direct)
        }
    }

    private var countries: String {
        form.draft.countries.isEmpty ? tr("rooms.setup.countries.everyone") : "\(form.draft.countries.count)"
    }

    private func label(_ key: String) -> some View {
        Text(tr(key)).onvoFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.text)
    }
}
