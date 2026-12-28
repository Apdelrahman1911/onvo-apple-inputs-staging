#if DEBUG
import SwiftUI

struct InputsPage: View {
    @State private var name = "Maya Lin"
    @State private var username = "maya_lin"
    @State private var password = "correct horse"
    @State private var bio = "I build small islands and race tracks. Send me your fastest lap, and I will try to beat it."
    @State private var search = ""
    @State private var query = "Mosslight"
    @State private var code = "482"
    @State private var wrongCode = "120934"
    @State private var message = ""
    @State private var isOn = true
    @State private var isOff = false

    var body: some View {
        GalleryGroup("OnvoTextField") {
            OnvoTextField(sample("Name", "الاسم"), text: $name, limit: 40)
            OnvoTextField(sample("Username", "اسم المستخدم"), text: $username, prefix: "@",
                          error: sample("This username is taken.", "اسم المستخدم محجوز."), isLatin: true)
                .textInputAutocapitalization(.never)
            OnvoTextField(sample("Password", "كلمة المرور"), text: $password,
                          hint: sample("Use at least 8 characters.", "استخدم 8 أحرف على الأقل."), isSecure: true, isLatin: true)
            OnvoTextField(sample("Bio", "نبذة"), text: $bio, limit: 80)
            OnvoTextField(sample("Email", "البريد الإلكتروني"), text: .constant(""), prompt: "name@example.com", isLatin: true)
                .disabled(true)
        }
        GalleryGroup("SearchField") {
            SearchField(text: $search, prompt: sample("Search games or creators", "ابحث عن ألعاب أو صنّاع"))
            SearchField(text: $query, prompt: sample("Search rooms", "ابحث عن غرف"), surface: .glass, isLoading: true)
        }
        GalleryGroup("CodeField") {
            CodeField(code: $code) { _ in }
            CodeField(code: $wrongCode, error: sample("That code isn’t right. Check it and try again.",
                                                      "الرمز غير صحيح. تحقق منه وحاول مجددًا.")) { _ in }
        }
        GalleryGroup("GrowingTextField") {
            HStack(alignment: .bottom, spacing: OnvoSpacing.sm) {
                GrowingTextField(text: $message, prompt: sample("Message", "رسالة"))
                    .padding(.vertical, 10)
                IconButton(.arrowUp, label: "Send", surface: .action, size: 36) { message = "" }
                    .disabled(message.isEmpty)
            }
            .padding(.leading, OnvoSpacing.lg)
            .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xxl))
        }
        GalleryGroup("OnvoToggleStyle") {
            Toggle(sample("Voice chat", "المحادثة الصوتية"), isOn: $isOn).toggleStyle(.onvo)
            Toggle(sample("Approve people first", "الموافقة قبل الانضمام"), isOn: $isOff).toggleStyle(.onvo)
            Toggle(sample("Spectators", "المشاهدون"), isOn: $isOn).toggleStyle(.onvo).disabled(true)
        }
        .onvoFont(.callout)
    }
}
#endif
