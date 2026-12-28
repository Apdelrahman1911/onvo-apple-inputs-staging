#if DEBUG
import SwiftUI

struct ToastsPage: View {
    private let toasts = ToastCenter.shared
    @State private var showsSheet = false

    var body: some View {
        GalleryGroup("ToastCenter") {
            FlowLayout {
                button("Success") { toasts.success(sample("Link copied", "تم نسخ الرابط")) }
                button("Undo") {
                    toasts.success(sample("Post deleted", "تم حذف المنشور"),
                                   action: Toast.Action(title: sample("Undo", "تراجع")) {
                                       toasts.info(sample("Post restored", "تمت استعادة المنشور"))
                                   })
                }
                button("Error") { toasts.failure(SampleFailure.rateLimited) }
                button("Two lines") {
                    toasts.show(Toast(title: sample("Ava invited you to play", "دعتك Ava إلى اللعب"),
                                      detail: "Mosslight · 5/8", icon: .games,
                                      action: Toast.Action(title: sample("Join", "انضم")) {}))
                }
                button("Queue of three") {
                    for name in ["Kenji", "Diego", "Sana"] {
                        toasts.info(sample("\(name) joined the room", "انضم \(name) إلى الغرفة"))
                    }
                }
                button("Above a sheet") { showsSheet = true }
            }
        }
        .sheet(isPresented: $showsSheet) {
            VStack(spacing: OnvoSpacing.lg) {
                SheetHeader(sample("Share", "مشاركة"))
                OnvoButton(sample("Copy link", "نسخ الرابط"), icon: .copy) { toasts.success(sample("Link copied", "تم نسخ الرابط")) }
                Spacer()
            }
            .background(OnvoColor.sheet)
        }
        GalleryGroup("ToastView") {
            ToastView(toast: Toast(title: sample("Link copied", "تم نسخ الرابط"), style: .success), center: toasts)
            ToastView(toast: Toast(title: sample("Couldn’t send your message", "تعذّر إرسال رسالتك"),
                                   detail: sample("You’re offline.", "أنت غير متصل."), icon: .offline, style: .error,
                                   action: Toast.Action(title: tr("common.retry")) {}), center: toasts)
        }
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        OnvoButton(title, kind: .secondary, action: action)
    }
}

struct EmptyPage: View {
    var body: some View {
        EmptyState(art: .rooms, title: sample("No open rooms yet", "لا توجد غرف مفتوحة بعد"),
                   message: sample("Start one and invite your friends.", "افتح غرفة وادعُ أصدقاءك.")) {
            OnvoButton(sample("Create room", "إنشاء غرفة"), icon: .plus) {}
        }
        EmptyState(icon: .bookmark, title: sample("Nothing saved", "لا شيء محفوظ"),
                   message: sample("Save a game to find it here.", "احفظ لعبة لتجدها هنا."))
        GalleryGroup("EmptyArt") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92))], spacing: OnvoSpacing.lg) {
                ForEach(EmptyArt.allCases) { art in
                    VStack(spacing: OnvoSpacing.xs) {
                        EmptyArtView(art: art, size: 88)
                        Text(verbatim: art.rawValue).onvoFont(.caption).foregroundStyle(OnvoColor.textTertiary)
                    }
                }
            }
        }
    }
}

struct ErrorsPage: View {
    var body: some View {
        InlineErrorState(error: SampleFailure.server) {}
        ForEach(SampleFailure.all, id: \.rawCode) { error in
            ErrorState(error) {}
            Hairline()
        }
    }
}

private enum SampleFailure {
    static let rateLimited = APIError(httpStatus: 429, rawCode: "rate_limited", message: "Too many requests")
    static let server = APIError(httpStatus: 500, rawCode: "internal_error", message: "Internal error")

    static let all = [
        APIError(httpStatus: 0, rawCode: "network_error", message: "The request timed out."),
        rateLimited,
        APIError(httpStatus: 404, rawCode: "not_found", message: "Not found"),
        APIError(httpStatus: 403, rawCode: "forbidden", message: "Forbidden"),
        APIError(httpStatus: 451, rawCode: "region_blocked", message: "Unavailable"),
        server,
    ]
}
#endif
