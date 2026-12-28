import SwiftUI

extension AppRouter {
    /// Opens a profile from the search, which keeps the face for the next time.
    func open(_ person: Author, from search: SearchModel) {
        search.opened.opened(person)
        open(.profile(person))
    }
}

/// Words to search for: the ones in the field, or earlier ones.
struct SearchWordRow: View {
    let word: String
    let icon: OnvoIcon
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SearchRowLabel {
                SearchRowIcon(icon: icon)
            } text: {
                Text(verbatim: word).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
            }
        }
        .buttonStyle(.pressable)
    }
}

/// Straight to the profile with the username that was typed. It is there from the first moment, and gets the face
/// and the name once somebody by that name is found.
struct SearchHandleRow: View {
    let handle: String
    let model: SearchModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        let person = model.named
        Button {
            if let person { router.open(person, from: model) } else { router.open(.profile(username: handle)) }
        } label: {
            SearchRowLabel {
                if let person {
                    Avatar(url: person.avatarUrl, name: person.name, size: OnvoSize.touch)
                } else {
                    SearchRowIcon(icon: .person)
                }
            } text: {
                Text(tr("search.goTo", ["name": OnvoFormat.leftToRight("@" + (person?.username ?? handle))]))
                    .onvoFont(.callout, weight: .semibold)
                    .foregroundStyle(OnvoColor.text)
                if let person {
                    MemberName(person.name, badges: person.badgeMarks, style: .label, weight: .regular).foregroundStyle(OnvoColor.textSecondary)
                }
            }
        }
        .buttonStyle(.pressable)
    }
}

/// Somebody who was found. Nothing here follows them: that belongs to their profile.
struct SearchPersonRow: View {
    let person: Author
    let model: SearchModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        PersonRow(person: person) { router.open(person, from: model) }
            .personMenu(person)
    }
}

/// The person who was meant, as large as the game that was meant.
struct SearchPersonHit: View {
    let person: Author
    let model: SearchModel
    @Environment(AppRouter.self) private var router

    private var bio: String {
        (person.bio ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    var body: some View {
        Button { router.open(person, from: model) } label: {
            HStack(spacing: OnvoSpacing.lg) {
                Avatar(url: person.avatarUrlLarge ?? person.avatarUrl, name: person.name, size: 72)
                VStack(alignment: .leading, spacing: 2) {
                    MemberName(person.name, badges: person.badgeMarks, style: .headline).foregroundStyle(OnvoColor.text)
                    Text(verbatim: OnvoFormat.leftToRight("@\(person.username)"))
                        .onvoFont(.label, weight: .regular)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .lineLimit(1)
                    if !bio.isEmpty {
                        Text(verbatim: bio)
                            .onvoFont(.label, weight: .regular)
                            .foregroundStyle(OnvoColor.text)
                            .lineLimit(2)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(OnvoSpacing.lg)
            .background(OnvoColor.card)
            .onvoCorners(OnvoRadius.card)
            .contentShape(RoundedRectangle.onvo(OnvoRadius.card))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.pressable)
        .personMenu(person)
    }
}

/// A round picture and up to two lines, for everything that is offered while somebody types.
struct SearchRowLabel<Picture: View, Words: View>: View {
    @ViewBuilder let picture: () -> Picture
    @ViewBuilder let text: () -> Words

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            picture()
            VStack(alignment: .leading, spacing: 1, content: text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct SearchRowIcon: View {
    let icon: OnvoIcon

    var body: some View {
        Icon(icon, size: 20)
            .foregroundStyle(OnvoColor.textSecondary)
            .frame(width: OnvoSize.touch, height: OnvoSize.touch)
            .background(OnvoColor.fill, in: Circle())
    }
}
