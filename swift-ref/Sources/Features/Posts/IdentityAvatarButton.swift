import SwiftUI

/// The own face as the switch between writing under one's name and writing as a guest. It turns
/// into the picture of a guest, and the field beside it says in words what that means.
struct IdentityAvatarButton: View {
    @Binding var isAnonymous: Bool
    let avatarUrl: String?
    let name: String
    var size: CGFloat = 36

    var body: some View {
        Button {
            Haptics.play(.tap)
            withOnvoAnimation(OnvoMotion.control) { isAnonymous.toggle() }
        } label: {
            // Both faces stay, so that the photo is there at once on the way back.
            ZStack {
                face(isShown: !isAnonymous) { Avatar(url: avatarUrl, name: name, size: size) }
                face(isShown: isAnonymous) { GuestAvatar(size: size) }
            }
            .overlay(alignment: .bottomTrailing) { mark }
            .frame(minWidth: OnvoSize.touch, minHeight: OnvoSize.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(tr("feed.thread.replyAs"))
        .accessibilityValue(tr(isAnonymous ? "compose.anon" : "compose.named"))
        .accessibilityHint(tr("compose.switchIdentity"))
    }

    private func face(isShown: Bool, @ViewBuilder _ avatar: () -> some View) -> some View {
        avatar().opacity(isShown ? 1 : 0).scaleEffect(isShown ? 1 : 0.7)
    }

    private var mark: some View {
        Image(onvo: .shuffle)
            .resizable()
            .scaledToFit()
            .frame(width: size * 0.3, height: size * 0.3)
            .foregroundStyle(OnvoColor.onAction)
            .frame(width: size * 0.46, height: size * 0.46)
            .background(OnvoColor.action, in: Circle())
            .background(OnvoColor.canvas, in: Circle().inset(by: -2))
            // Alignment turns around in Arabic, an offset does not, so there is none.
            .padding(-2)
    }
}
