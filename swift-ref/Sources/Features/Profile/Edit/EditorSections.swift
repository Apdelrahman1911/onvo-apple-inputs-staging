import SwiftUI

/// Up to twelve topics that shape the feed.
struct EditorInterests: View {
    @Binding var draft: ProfileDraft

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            SectionHeader(tr("settings.profileForm.interests"), subtitle: tr("settings.profileForm.interestsDescription")) {
                CharacterCount(draft.interests.count, limit: ProfileUpdate.maxInterests)
            }
            FlowLayout(spacing: OnvoSpacing.sm, lineSpacing: 0) {
                ForEach(ProfileDraft.topics(chosen: draft.interests), id: \.self) { topic in
                    let isOn = draft.interests.contains(topic)
                    Chip(Self.title(topic), isOn: isOn) {
                        Haptics.play(.select)
                        draft.toggleInterest(topic)
                    }
                    .disabled(!isOn && !draft.canAddInterest)
                }
            }
        }
    }

    /// A topic that is newer than this build has no text of ours.
    private static func title(_ topic: String) -> String {
        Category(rawValue: topic) == nil ? topic.replacingOccurrences(of: "_", with: " ").capitalized : tr("topic.\(topic)")
    }
}

/// How the page on the web looks. It changes nothing inside the app.
/// The server draws a picture of this very page for every look.
struct EditorSkins: View {
    @Binding var skin: ProfileSkin
    let looks: [ProfileLook]
    let canPreview: Bool
    let onPreview: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize


    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: OnvoSpacing.lg)) : AnyLayout(HStackLayout(alignment: .top, spacing: OnvoSpacing.md))
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("editProfile.skin.title")) {
                OnvoButton(tr("editProfile.skin.preview"), icon: .arrowUpRight, kind: .plain, size: .small, action: onPreview)
                    .disabled(!canPreview)
            }
            layout { ForEach(looks) { card($0) } }
            if let look = looks.first(where: { $0.skin == skin }) { Hint(look.about.shown()) }
        }
    }

    private func card(_ look: ProfileLook) -> some View {
        let isOn = look.skin == skin
        return Button {
            Haptics.play(.select)
            skin = look.skin
        } label: {
            VStack(spacing: OnvoSpacing.md) {
                picture(look, isOn: isOn)
                HStack(spacing: 6) {
                    Icon(.checkCircle, filled: true, size: 18).foregroundStyle(OnvoColor.ring).opacity(isOn ? 1 : 0)
                    Text(look.name.shown()).onvoFont(.callout, weight: .semibold)
                        .foregroundStyle(isOn ? OnvoColor.text : OnvoColor.textSecondary)
                }
                // The name stands in the middle with and without the mark.
                .padding(.trailing, 24)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .onvoAnimation(OnvoMotion.control, value: isOn)
        .accessibilityLabel(look.name.shown())
        .accessibilityHint(look.about.shown())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func picture(_ look: ProfileLook, isOn: Bool) -> some View {
        Color.clear
            .aspectRatio(look.image.ratio, contentMode: .fit)
            .overlay { RemoteImage(look.image.url) { absent($0) } }
            .clipShape(RoundedRectangle.onvo(OnvoRadius.xxl))
            .overlay { RoundedRectangle.onvo(OnvoRadius.xxl).strokeBorder(OnvoColor.hairline, lineWidth: 0.5) }
            .padding(4)
            .overlay { RoundedRectangle.onvo(OnvoRadius.xxl + 4).strokeBorder(OnvoColor.ring, lineWidth: 2.5).opacity(isOn ? 1 : 0) }
    }

    private func absent(_ absence: ImageAbsence) -> some View {
        OnvoColor.fill.overlay {
            if absence == .loading { ProgressView() } else { Icon(.person, size: 28).foregroundStyle(OnvoColor.textTertiary) }
        }
    }
}

/// One address for each network.
struct EditorLinks: View {
    @Binding var draft: ProfileDraft

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("settings.profileForm.links"))
            // Links of a kind this build does not know stay stored and are not shown.
            ForEach($draft.links) { $link in
                if let kind = link.kind {
                    row($link, kind)
                }
            }
            if !draft.unusedLinks.isEmpty {
                Menu {
                    ForEach(draft.unusedLinks, id: \.self) { type in
                        Button { withOnvoAnimation { draft.addLink(type) } } label: { Text(verbatim: type.label) }
                    }
                } label: {
                    OnvoButtonLabel(tr("settings.profileForm.addLink"), icon: .plus)
                }
                .buttonStyle(.onvo(.secondary))
            }
        }
    }

    private func row(_ link: Binding<ProfileDraft.Link>, _ kind: LinkType) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: OnvoSpacing.md) {
                SocialMark(kind, size: 20).foregroundStyle(OnvoColor.text)
                TextField(kind.label, text: link.url)
                    .onvoFont(.body)
                    .foregroundStyle(OnvoColor.text)
                    .tint(OnvoColor.accent)
                    .keyboardType(kind == .gm ? .emailAddress : .URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityLabel(kind.label)
                IconButton(.close, label: "\(tr("settings.profileForm.removeLink")), \(kind.label)",
                           tint: OnvoColor.textTertiary, size: 36) {
                    let id = link.wrappedValue.id
                    withOnvoAnimation { draft.links.removeAll { $0.id == id } }
                }
            }
            .padding(.leading, OnvoSpacing.lg)
            .padding(.trailing, 6)
            .frame(minHeight: 52)
            .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
            if link.wrappedValue.isInvalid { Hint(tr("editProfile.link.invalid"), icon: .alert, tone: .danger) }
        }
    }
}
