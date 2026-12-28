import MapKit
import SwiftUI

/// The little that is known about somebody who asked without a name. Never enough to find them.
struct SenderHintsSheet: View {
    let question: Message
    @Environment(AppModel.self) private var model
    @State private var place: SenderLocation?
    @State private var showsPlans = false

    private var isLocked: Bool { question.senderHint == .locked || question.senderHint == nil }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("inbox.senderInfo.title"), subtitle: tr(isLocked ? "inbox.senderInfo.lockedSubtitle" : "inbox.senderInfo.subtitle"))
            ScrollView {
                VStack(spacing: OnvoSpacing.lg) {
                    if let place, let lat = place.lat, let lng = place.lng {
                        CountryMap(latitude: lat, longitude: lng).transition(.opacity)
                    }
                    GroupedSection(isRaised: true) { rows }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.vertical, OnvoSpacing.md)
            }
            if isLocked {
                OnvoButton(tr("inbox.hint.bannerCta"), icon: .lock, size: .large, fullWidth: true) {
                    showsPlans = true
                }
                .padding(OnvoSpacing.page)
            }
        }
        .onvoAnimation(value: place != nil)
        .onvoAnimation(value: isLocked)
        .plansSheet(isPresented: $showsPlans, focus: MembershipFocus(plan: .plus, topic: .messages))
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task(id: isLocked) {
            // The map is a bonus: without coordinates, or without an answer, the rows say it all.
            guard !isLocked else { return }
            place = try? await model.api.questions.senderLocation(messageId: question.id)
        }
    }

    @ViewBuilder
    private var rows: some View {
        switch question.senderHint {
        case .revealed(_, let country, let device):
            OnvoRow(tr("inbox.senderInfo.location"), icon: .mapPin, value: self.country(country))
            OnvoRow(tr("inbox.senderInfo.device"), icon: .phoneDevice, value: device ?? tr("inbox.hint.unknownDevice"))
        case .locked, nil:
            locked("inbox.senderInfo.location", .mapPin)
            locked("inbox.senderInfo.device", .phoneDevice)
        }
        if let label = question.inboxLabel {
            OnvoRow(tr("inbox.senderInfo.senderId"), icon: .hashtag, value: OnvoFormat.leftToRight(label))
        }
        OnvoRow(tr("inbox.senderInfo.asked"), icon: .clock, value: QuestionTime.spoken(question))
    }

    private func locked(_ title: String, _ icon: OnvoIcon) -> some View {
        OnvoRow(tr(title), icon: icon) {
            Icon(.lock, filled: true, size: 18).foregroundStyle(OnvoColor.textTertiary)
        }
    }

    private func country(_ code: String?) -> String {
        code.flatMap { OnvoCountry.byCode[$0.uppercased()] }?.name() ?? tr("inbox.hint.unknownLocation")
    }
}

/// The region around a country, on purpose without a pin: a pin would look like an address.
private struct CountryMap: View {
    let latitude: Double
    let longitude: Double

    var body: some View {
        Map(initialPosition: .region(region), interactionModes: []) {}
            .frame(height: 170)
            .allowsHitTesting(false)
            .onvoCorners(OnvoRadius.xl)
            .artEdge(OnvoRadius.xl)
            .overlay(alignment: .topLeading) {
                Text(tr("inbox.senderInfo.approx"))
                    .onvoFont(.caption, weight: .semibold)
                    .foregroundStyle(OnvoColor.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(OnvoColor.cardRaised, in: Capsule())
                    .padding(10)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("inbox.senderInfo.approx"))
    }

    private var region: MKCoordinateRegion {
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                           latitudinalMeters: 1_400_000, longitudinalMeters: 1_400_000)
    }
}
