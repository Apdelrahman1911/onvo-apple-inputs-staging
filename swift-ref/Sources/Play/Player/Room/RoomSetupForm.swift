import SwiftUI

/// Who may come in, and everything else about a new room. What the plan does not include
/// is said here and not after the tap.
struct RoomSetupForm: View {
    @Bindable var entry: RoomEntryModel
    @State private var showsPlans = false

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            visibility
            GroupedSection(isRaised: true) {
                ToggleRow(tr("player.entry.approval"), icon: .hand, isOn: $entry.draft.approval)
                options
            }
        }
        .onvoAnimation(OnvoMotion.control, value: entry.draft.visibility)
        .task { await entry.loadBenefits() }
        .plansOverPlayer(isPresented: $showsPlans, entry: entry)
    }

    private var visibility: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Text(tr("player.entry.visibility"))
                .onvoFont(.meta, weight: .semibold)
                .foregroundStyle(OnvoColor.text)
            AdaptiveRow {
                ForEach(RoomDraft.Visibility.allCases, id: \.self) { choice in
                    ChoiceTile(isOn: entry.draft.visibility == choice) { entry.draft.visibility = choice } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Icon(choice.icon, filled: entry.draft.visibility == choice, size: 20).accessibilityHidden(true)
                            Text(tr(choice.titleKey)).onvoFont(.label).multilineTextAlignment(.leading)
                        }
                        .padding(.vertical, 10)
                        .frame(maxHeight: .infinity, alignment: .top)
                    }
                }
            }
            // Tiles next to each other are as tall as the longest title needs.
            .fixedSize(horizontal: false, vertical: true)
            if entry.draft.visibility == .code {
                CodeInput(prompt: tr("player.entry.codeChoose"), text: $entry.draft.code).transition(.opacity)
            }
        }
        .sensoryFeedback(.selection, trigger: entry.draft.visibility)
    }

    @ViewBuilder
    private var options: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            if let benefits = entry.benefits {
                Hint(PlayerText.plan(benefits), icon: benefits.tier == "free" ? .info : .sparkles)
            }
            OnvoTextField(tr("player.entry.name"), text: $entry.draft.name, prompt: entry.draft.limits.title, limit: RoomDraft.maxName)
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, OnvoSpacing.sm)
        seats
        RoomCountries(codes: entry.draft.countries) { entry.draft.countries = $0 }
        if entry.draft.limits.allowsGuests {
            ToggleRow(tr("player.entry.allowGuests"), isOn: $entry.draft.guests)
        }
        ToggleRow(tr("player.entry.roomChat"), isOn: $entry.draft.chat)
        voice
        ToggleRow(tr("player.entry.direct"), isOn: $entry.draft.direct)
    }

    private var seats: some View {
        let range = entry.draft.limits.seats
        return OnvoRow(tr("player.entry.seats")) {
            Stepper(value: $entry.draft.seats, in: range) {
                Text(verbatim: "\(entry.draft.seats)")
                    .onvoFont(.headline)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.text)
            }
            .fixedSize()
            .disabled(range.count == 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("player.entry.seats"))
        .accessibilityValue("\(entry.draft.seats)")
        .accessibilityAdjustableAction { direction in
            let next = entry.draft.seats + (direction == .increment ? 1 : -1)
            if range.contains(next) { entry.draft.seats = next }
        }
    }

    /// Without Plus the switch would promise something the room can not do.
    @ViewBuilder
    private var voice: some View {
        if entry.benefits?.voiceIncluded == true {
            ToggleRow(tr("player.entry.voiceChat"), isOn: $entry.draft.voice)
        } else if entry.benefits != nil {
            ActionRow(tr("player.entry.voiceChat"), detail: tr("player.plan.voiceNeedsPlus"), accessory: .chevron) {
                showsPlans = true
            }
        }
    }
}

/// The code of a room. Written left to right, and case matters.
struct CodeInput: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        OnvoTextField(tr("player.entry.code"), text: $text, prompt: prompt, limit: RoomCode.maxLength, isLatin: true)
    }
}

private extension RoomDraft.Visibility {
    var titleKey: String {
        switch self {
        case .link: "player.entry.accessLink"
        case .listed: "player.entry.accessPublic"
        case .code: "player.entry.accessCode"
        }
    }

    var icon: OnvoIcon {
        switch self {
        case .link: .link
        case .listed: .globe
        case .code: .key
        }
    }
}
