import SwiftUI
import OnvoPlay

/// What only the host can change.
struct RoomControls: View {
    let room: RoomSnapshot
    let control: RoomControlModel
    let entry: RoomEntryModel
    @State private var showsPlans = false

    var body: some View {
        GroupedSection(tr("player.room.controls"), isRaised: true) {
            RoomSwitch(tr("player.room.public"), icon: .globe, item: .listed, value: room.listing.listed, control: control)
            RoomSwitch(tr("player.room.approval"), icon: .hand, item: .approval, value: room.listing.requiresApproval, control: control)
            RoomSwitch(tr("player.room.chat"), icon: .chat, item: .chat, value: room.chat, control: control)
            if room.voiceAvailable {
                RoomSwitch(tr("player.room.voice"), icon: .mic, item: .voice, value: room.voice, control: control)
            }
            RoomCountries(codes: room.listing.allowedCountries, control: control) {
                control.run("countries", .countries($0))
            }
            .disabled(control.isBusy("countries"))
        }
        // The game decides about its channels during a round.
        if !room.audience.managed { ChannelSettings(room: room, control: control) }
        if !room.banned.isEmpty { bans }
        if control.needsPlus {
            InfoNote(tr("player.error.voice_plus_required"), icon: .mic, tone: .highlight,
                     actionTitle: tr("player.plus.explore")) { showsPlans = true }
                .plansOverPlayer(isPresented: $showsPlans, entry: entry)
        }
    }

    /// The room only remembers seats of banned people, not their names.
    private var bans: some View {
        GroupedSection(tr("player.room.banned"), isRaised: true) {
            ForEach(room.banned, id: \.self) { seat in
                let name = tr("player.member.player", ["code": String(seat.suffix(4)).uppercased()])
                OnvoRow(name) {
                    OnvoButton(tr("player.room.unban"), kind: .secondary, size: .small, isLoading: control.isBusy("unban/\(seat)")) {
                        control.run("unban/\(seat)", .unban(member: seat), haptic: .select)
                    }
                    .accessibilityLabel("\(tr("player.room.unban")) · \(name)")
                }
            }
        }
    }
}

/// Groups, who can write and speak to whom, and how far voices carry.
private struct ChannelSettings: View {
    let room: RoomSnapshot
    let control: RoomControlModel
    @State private var isOpen = false
    @State private var label = ""
    @State private var range = ""
    @State private var removing: RoomGroup?

    private var channels: RoomChannels { room.channels }

    var body: some View {
        GroupedSection(isRaised: true) {
            DisclosureRow(title: tr("player.channels.title"), icon: .layers,
                          value: channels.groups.isEmpty ? nil : "\(channels.groups.count)", isOpen: $isOpen)
            if isOpen { content.transition(.opacity) }
        }
        .onvoAnimation(OnvoMotion.control, value: isOpen)
        .onvoAnimation(OnvoMotion.control, value: channels.groups)
        .confirmationDialog(tr("player.channels.removeAsk"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { group in
            Button(tr("player.channels.remove"), role: .destructive) { control.edit(.remove(id: group.id)) }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: { Text(verbatim: $0.label) }
    }

    @ViewBuilder
    private var content: some View {
        OnvoRow(tr("player.channels.text")) {
            Picker(tr("player.channels.text"), selection: Binding(get: { channels.chat }, set: { control.edit(.chat($0)) })) {
                Text(tr("player.channels.room")).tag(RoomChannels.Chat.room)
                Text(tr("player.channels.both")).tag(RoomChannels.Chat.both)
                Text(tr("player.channels.group")).tag(RoomChannels.Chat.group)
            }
            .labelsHidden()
        }
        if room.voiceAvailable {
            OnvoRow(tr("player.channels.voice")) {
                Picker(tr("player.channels.voice"), selection: Binding(get: { channels.voice }, set: { control.edit(.voice($0)) })) {
                    Text(tr("player.channels.room")).tag(RoomChannels.Voice.room)
                    Text(tr("player.channels.choice")).tag(RoomChannels.Voice.choice)
                    Text(tr("player.channels.group")).tag(RoomChannels.Voice.group)
                }
                .labelsHidden()
            }
        }
        ToggleRow(tr("player.channels.direct"),
                  isOn: Binding(get: { ChannelEdit.allowsDirect(channels) }, set: { control.edit(.direct($0)) }))
            .disabled(channels.chat == .group)
        ForEach(channels.groups) { group in
            OnvoRow(group.label, value: "\(room.members.filter { $0.group == group.id }.count)") {
                IconButton(.trash, label: "\(tr("player.channels.remove")) · \(group.label)", size: 34) { removing = group }
            }
        }
        if channels.groups.count < ChannelEdit.maxGroups { add }
        if room.voiceAvailable { distance }
        Hint(tr("player.channels.hint"))
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.vertical, OnvoSpacing.sm)
    }

    private var add: some View {
        HStack(alignment: .bottom, spacing: OnvoSpacing.sm) {
            OnvoTextField(tr("player.channels.groupName"), text: $label, limit: ChannelEdit.maxLabel)
                .onSubmit(addGroup)
            IconButton(.plus, label: tr("player.channels.add"), surface: .action, action: addGroup)
                .disabled(isBlank)
                .padding(.bottom, 3)
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, OnvoSpacing.sm)
    }

    private var isBlank: Bool { label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func addGroup() {
        guard !isBlank else { return }
        control.edit(.add(id: ChannelEdit.newGroupID(), label: label))
        label = ""
    }

    private var distance: some View {
        OnvoTextField(tr("player.channels.range"), text: $range, prompt: tr("player.channels.rangeOff"),
                      hint: tr("player.channels.rangeHint"), isLatin: true)
            .keyboardType(.numberPad)
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.vertical, OnvoSpacing.sm)
            .onChange(of: channels.range, initial: true) { range = Self.text($1) }
            // The number pad has no return key, so the room hears about it after a pause.
            .task(id: range) {
                guard (try? await Task.sleep(for: .milliseconds(900))) != nil else { return }
                let next = ChannelEdit.range(typed: range)
                // An unfinished or unchanged number is nothing to tell anybody.
                guard range.isEmpty || next != nil, range != Self.text(channels.range) else { return }
                control.edit(.range(next))
            }
    }

    private static func text(_ range: Double?) -> String { range.map { String(Int($0)) } ?? "" }
}
