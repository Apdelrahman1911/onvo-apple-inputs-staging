#if DEBUG
import SwiftUI

struct ControlsPage: View {
    private enum Feed { case forYou, following }
    private enum Section { case store, rooms, library }
    private enum Billing { case monthly, yearly }
    private enum Genre { case all, adventure, sandbox, action, racing, puzzle }
    private enum Tab { case posts, games, replies, saved }

    @State private var feed = Feed.forYou
    @State private var section = Section.store
    @State private var billing = Billing.yearly
    @State private var genre = Genre.all
    @State private var tab = Tab.posts
    @State private var hasOpenSeats = true
    @State private var isPicked = true
    @State private var isSaved = true

    var body: some View {
        GalleryGroup("OnvoButton") {
            OnvoButton(sample("Play now", "العب الآن"), icon: .play, size: .large, fullWidth: true) {}
            FlowLayout {
                OnvoButton(sample("Follow", "متابعة"), icon: .plus) {}
                OnvoButton(sample("Remix", "أعد المزج"), icon: .shuffle, kind: .secondary) {}
                OnvoButton(sample("Follow", "متابعة"), kind: .inverse, size: .small) {}
                OnvoButton(sample("Leave room", "مغادرة الغرفة"), kind: .destructive, size: .small) {}
                OnvoButton(sample("Not now", "ليس الآن"), kind: .plain) {}
                OnvoButton(sample("Sending", "جارٍ الإرسال"), isLoading: true) {}
                OnvoButton(sample("Join", "انضم")) {}.disabled(true)
            }
        }
        GalleryGroup("IconButton") {
            FlowLayout {
                IconButton(.bookmark, label: "Save", surface: .fill, isOn: isSaved) { isSaved.toggle() }
                IconButton(.share, label: "Share", surface: .fill) {}
                IconButton(.bell, label: "Notifications", surface: .glass, badge: 12) {}
                IconButton(.plus, label: "Create", surface: .action) {}
                IconButton(.more, label: "More") {}
            }
        }
        GalleryGroup("SegmentedPills") {
            SegmentedPills(selection: $feed, choices: [
                Choice(.forYou, sample("For you", "لك")), Choice(.following, sample("Following", "تتابعهم")),
            ], size: .compact)
            SegmentedPills(selection: $section, choices: [
                Choice(.store, sample("Store", "المتجر"), icon: .store),
                Choice(.rooms, sample("Rooms", "الغرف"), icon: .people, count: 8),
                Choice(.library, sample("Library", "مكتبتي"), icon: .library),
            ], fullWidth: true)
            SegmentedPills(selection: $billing, choices: [
                Choice(.monthly, sample("Monthly", "شهري")),
                Choice(.yearly, sample("Yearly", "سنوي"), note: sample("17% off", "وفّر 17%")),
            ], fullWidth: true)
        }
        GalleryGroup("ChipBar", inset: 0) {
            ChipBar(selection: $genre, choices: [
                Choice(.all, sample("All games", "كل الألعاب"), icon: .grid),
                Choice(.adventure, sample("Adventure", "مغامرات"), count: 24),
                Choice(.sandbox, sample("Sandbox", "عوالم حرة"), count: 9),
                Choice(.action, sample("Action", "أكشن"), count: 112),
                Choice(.racing, sample("Racing", "سباقات"), count: 17),
                Choice(.puzzle, sample("Puzzle", "ألغاز")),
            ])
            ChipRow {
                Chip("Mosslight", icon: .games, isOn: isPicked, showsClear: true) { isPicked.toggle() }
                Chip(sample("Open seats", "غرف متاحة"), icon: .check, isOn: hasOpenSeats) { hasOpenSeats.toggle() }
                Chip(sample("Voice", "محادثة صوتية"), icon: .mic) {}.disabled(true)
            }
        }
        GalleryGroup("PlainTabs", inset: 0) {
            PlainTabs(selection: $tab, choices: tabs)
            PlainTabs(selection: $tab, choices: tabs, arrangement: .equal)
        }
    }

    private var tabs: [Choice<Tab>] {
        [
            Choice(.posts, sample("Posts", "المنشورات")), Choice(.games, sample("Games", "الألعاب"), count: 3),
            Choice(.replies, sample("Replies", "الردود")), Choice(.saved, sample("Saved", "المحفوظات")),
        ]
    }
}
#endif
