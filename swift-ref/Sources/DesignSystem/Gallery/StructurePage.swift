#if DEBUG
import SwiftUI

struct StructurePage: View {
    @State private var isPrivate = true
    @State private var allowsReplies = false
    @State private var showsBar = false

    var body: some View {
        GalleryGroup("SectionHeader") {
            SectionHeader(sample("Top rated", "الأعلى تقييمًا"), actionTitle: sample("See all", "عرض الكل")) {}
            SectionHeader(sample("Rooms", "الغرف"), subtitle: sample("People playing right now", "أشخاص يلعبون الآن"), count: 4) {
                OnvoButton(sample("Create room", "إنشاء غرفة"), icon: .plus, kind: .secondary, size: .small) {}
            }
        }
        GalleryGroup("GroupedSection", inset: 0) {
            GroupedSection(sample("Account", "الحساب"),
                           footer: sample("Only people you accept can see your posts.", "لا يرى منشوراتك إلا من تقبلهم.")) {
                ActionRow(sample("Sign-in and security", "تسجيل الدخول والأمان"),
                          detail: sample("Username, email, phone and password", "اسم المستخدم والبريد والهاتف وكلمة المرور"),
                          icon: .key, accessory: .chevron) {}
                ActionRow(sample("Language", "اللغة"), icon: .language, value: sample("English", "العربية"), accessory: .chevron) {}
                ActionRow(sample("Follow requests", "طلبات المتابعة"), icon: .personPlus, badge: 3, accessory: .chevron) {}
                ToggleRow(sample("Private account", "حساب خاص"), icon: .lock, isOn: $isPrivate)
                ToggleRow(sample("Allow replies", "السماح بالردود"), detail: sample("Off while your account is private", "متوقف ما دام حسابك خاصًا"),
                          icon: .comment, isOn: $allowsReplies)
                    .disabled(isPrivate)
                ActionRow(sample("Help and support", "المساعدة والدعم"), icon: .support, accessory: .external) {}
                ActionRow(sample("Exporting your data", "تصدير بياناتك"), icon: .download, isLoading: true) {}
                ActionRow(sample("Sign out", "تسجيل الخروج"), icon: .signOut, isDestructive: true) {}
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        GalleryGroup("Card, Hairline, InfoNote") {
            Card {
                Text(sample("Your plan", "خطتك")).onvoFont(.headline)
                Hairline()
                Text(sample("Plus renews on January 12.", "تتجدد Plus في 12 يناير.")).onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
            }
            InfoNote(sample("Guests can join, but their progress isn’t saved.", "يمكن للضيوف الانضمام، لكن تقدّمهم لا يُحفظ."))
            InfoNote(sample("Rooms with voice are part of Plus.", "الغرف الصوتية من مزايا Plus."), icon: .sparkles,
                     tone: .highlight, actionTitle: sample("See plans", "عرض الخطط")) {}
            InfoNote(sample("This room closes in five minutes.", "تُغلق هذه الغرفة بعد خمس دقائق."), icon: .clock, tone: .warning)
            InfoNote(sample("Deleting a game can’t be undone.", "لا يمكن التراجع عن حذف اللعبة."), icon: .warning, tone: .danger)
        }
        GalleryGroup("SheetHeader", inset: 0) {
            SheetHeader(sample("Create room", "إنشاء غرفة"), subtitle: "Mosslight", onClose: {}, leading: {
                Icon(.games, filled: true, size: 22)
                    .frame(width: 44, height: 44)
                    .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.lg))
            }, trailing: {
                IconButton(.share, label: "Share", surface: .fill, size: 34) {}
            })
        }
        GalleryGroup("BottomActionBar") {
            OnvoButton(sample("Show the bar in a page", "اعرض الشريط في صفحة"), kind: .secondary) { showsBar = true }
        }
        .sheet(isPresented: $showsBar) { BottomBarSample() }
    }
}

/// The bar needs something that scrolls underneath it.
struct BottomBarSample: View {
    var body: some View {
        ScrollView {
            LazyVStack(spacing: OnvoSpacing.md) {
                SheetHeader("Mosslight")
                ForEach(0..<12, id: \.self) { _ in
                    Card { Text(sample("Explore the island on foot.", "استكشف الجزيرة سيرًا.")).onvoFont(.body) }
                        .padding(.horizontal, OnvoSpacing.page)
                }
            }
        }
        .background(OnvoColor.sheet)
        .bottomActionBar {
            OnvoButton(sample("Play now", "العب الآن"), icon: .play, kind: .glassAction, size: .large, fullWidth: true) {}
            OnvoButton(sample("Together", "معًا"), icon: .people, kind: .glass, size: .large) {}
        }
    }
}
#endif
