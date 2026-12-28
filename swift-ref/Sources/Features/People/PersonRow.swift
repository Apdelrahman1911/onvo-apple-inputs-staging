import SwiftUI

/// A person in any list: face, name with seals, handle, and one control at the end that keeps
/// its own taps.
///
///     PersonRow(person: author) { FollowControl(author) }
///     PersonRow(person: author, onOpen: { recents.opened(author) }) { … }
struct PersonRow<Trailing: View>: View {
    private let person: Author
    /// When they did what the list is about, after the handle.
    private let time: String?
    private let mark: PersonMark?
    private let onOpen: (() -> Void)?
    private let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameter onOpen: replaces opening the profile, for lists in a sheet that has to close first.
    init(person: Author, time: String? = nil, mark: PersonMark? = nil, onOpen: (() -> Void)? = nil,
         @ViewBuilder trailing: () -> Trailing) {
        self.person = person
        self.time = time
        self.mark = mark
        self.onOpen = onOpen
        self.trailing = trailing()
    }

    var body: some View {
        // Next to a button there is no room for a name in the largest text sizes.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.sm))
            : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        layout {
            opening.buttonStyle(.pressable)
            trailing
        }
        .padding(.vertical, 6)
        .frame(minHeight: 60)
    }

    @ViewBuilder
    private var opening: some View {
        if let onOpen {
            Button(action: onOpen) { identity }
        } else {
            NavigationLink(value: Route.profile(person)) { identity }
        }
    }

    private var identity: some View {
        HStack(spacing: OnvoSpacing.md) {
            Avatar(url: person.avatarUrl, name: person.name, size: 44)
                .overlay(alignment: .bottomTrailing) { if let mark { mark.offset(x: 4, y: 3) } }
            VStack(alignment: .leading, spacing: 1) {
                MemberName(person.name, badges: person.badgeMarks, style: .callout, weight: .semibold)
                    .foregroundStyle(OnvoColor.text)
                HStack(spacing: 4) {
                    Text(verbatim: OnvoFormat.leftToRight("@\(person.username)"))
                    if let time, !time.isEmpty {
                        Text(verbatim: "·")
                        PostTime(createdAt: time).fixedSize()
                    }
                }
                .onvoFont(.label, weight: .regular)
                .foregroundStyle(OnvoColor.textSecondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// What somebody did, on their face.
struct PersonMark: View {
    let icon: OnvoIcon
    let color: Color
    /// Of the icon.
    let ink: Color

    static let like = PersonMark(icon: .heart, color: OnvoColor.heart, ink: .white)
    static let repost = PersonMark(icon: .repost, color: OnvoColor.repost, ink: OnvoColor.canvas)

    var body: some View {
        Icon(icon, filled: true, size: 12)
            .foregroundStyle(ink)
            .frame(width: 19, height: 19)
            .background(color, in: Circle())
            .padding(2)
            .background(OnvoColor.sheet, in: Circle())
            .accessibilityHidden(true)
    }
}

extension PersonRow where Trailing == EmptyView {
    init(person: Author, onOpen: (() -> Void)? = nil) {
        self.init(person: person, onOpen: onOpen) { EmptyView() }
    }
}

extension View {
    /// The margin of a list of people, and its width on an iPad.
    func peopleColumn() -> some View { padding(.horizontal, OnvoSpacing.page).readableWidth() }
}

extension AppRouter {
    /// Opens the next sheet after the one of this screen has gone. Two can not be up at once.
    func afterClosing(_ dismiss: DismissAction, _ action: @escaping (AppRouter) -> Void) {
        dismiss()
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            action(self)
        }
    }
}
