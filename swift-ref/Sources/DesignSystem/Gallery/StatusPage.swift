#if DEBUG
import SwiftUI

struct StatusPage: View {
    @State private var seats = 5

    var body: some View {
        GalleryGroup("FactPill") {
            FlowLayout(spacing: OnvoSpacing.lg) {
                FactPill(.people, sample("1–8 players", "1–8 لاعبين"), surface: .plain)
                FactPill(.playCircle, sample("43 plays", "43 مرة لعب"), surface: .plain)
                FactPill(.personCheck, sample("Guests", "ضيوف"), surface: .plain)
            }
            FlowLayout {
                FactPill(.games, sample("Adventure", "مغامرات"))
                FactPill(.mic, sample("Voice", "صوت"))
                FactPill(nil, sample("Updated today", "حُدّثت اليوم"))
            }
        }
        GalleryGroup("StatusChip") {
            FlowLayout { ForEach(StatusChip.Kind.allCases) { StatusChip($0) } }
            art {
                FlowLayout {
                    StatusChip(.live, isOnArt: true)
                    StatusChip(.draft, isOnArt: true)
                    StatusChip(.new, isOnArt: true)
                    FactPill(.people, "5/8", surface: .onArt)
                }
            }
        }
        GalleryGroup("LiveDot, SeatMeter") {
            HStack(spacing: OnvoSpacing.md) {
                LiveDot(size: 10)
                Text(sample("Playing now", "يلعبون الآن")).onvoFont(.label)
            }
            HStack(spacing: OnvoSpacing.lg) {
                SeatMeter(used: seats, total: 8)
                Stepper("", value: $seats, in: 0...8).labelsHidden()
            }
            SeatMeter(used: 4, total: 4)
            SeatMeter(used: 11, total: 16)
        }
        GalleryGroup("Hint") {
            Hint(sample("People see this name in rooms.", "يظهر هذا الاسم في الغرف."), icon: .info)
            Hint(sample("This username is free.", "اسم المستخدم متاح."), icon: .checkCircle, tone: .success)
            Hint(sample("You can change it again in 14 days.", "يمكنك تغييره مجددًا بعد 14 يومًا."), icon: .clock, tone: .warning)
            Hint(sample("Use at least 8 characters.", "استخدم 8 أحرف على الأقل."), icon: .alert, tone: .danger)
        }
        GalleryGroup("CountBadge") {
            HStack(spacing: OnvoSpacing.lg) { CountBadge(1); CountBadge(12); CountBadge(240) }
        }
        GalleryGroup("Skeleton", inset: 0) {
            SkeletonList(2) { SkeletonRow() }
            HStack(spacing: OnvoSpacing.md) { SkeletonGameCard(); SkeletonGameCard() }
                .padding(.horizontal, OnvoSpacing.page)
                .skeleton()
            SkeletonPost(showsMedia: true).padding(.horizontal, OnvoSpacing.page).skeleton()
        }
        GalleryGroup("OfflineBanner", inset: 0) {
            OfflineNote(text: tr("ui.offline.banner"))
        }
    }

    /// A drawn stand-in for a cover, bright enough to test the contrast on it.
    private func art(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(OnvoSpacing.md)
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .bottomLeading)
            .background(LinearGradient(colors: [Color(hex: 0xFFC46B), Color(hex: 0x3FA7A0)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .onvoCorners(OnvoRadius.xl)
    }
}
#endif
