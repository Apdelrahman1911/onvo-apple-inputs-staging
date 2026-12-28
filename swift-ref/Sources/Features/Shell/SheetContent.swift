import SwiftUI

/// The one place that knows which view belongs to an app-wide sheet.
struct SheetContent: View {
    let sheet: AppSheet

    var body: some View {
        switch sheet {
        case .signIn(let reason): SignInSheet(reason: reason)
        case .compose(let draft): ComposeSheet(draft: draft)
        case .composeStory(let draft): StoryComposerView(draft: draft)
        case .shareGame(let game, let room):
            GameShareSheet(game: game, room: room)
        case .share(let item): ShareSheet(item: item)
        case .createRoom(let game): CreateRoomSheet(game: game)
        case .remix(let game): RemixSheet(game: game)
        case .roomPreview(let room): RoomPreviewSheet(target: room)
        case .profile(let target): ProfileSheetPage(target: target)
        case .report(let target): ReportSheet(target: target)
        case .membership(let focus): MembershipView(focus: focus)
        case .gift(let person): GiftSheet(person: person)
        case .giftArrival(let order): GiftArrivalView(order: order)
        case .pinGame(let game): PinGameSheet(game: game)
        case .myLink: MyLinkView()
        case .resetPassword(let token): PasswordResetView(token: token)
        case .verifyEmail(let token): EmailVerificationView(token: token)
        case .agentRequest(let id): AgentApprovalView(requestID: id)
        case .authorize(let url): AuthorizeView(url: url)
        case .page(let url): SafariView(url: url).ignoresSafeArea()
        }
    }
}
