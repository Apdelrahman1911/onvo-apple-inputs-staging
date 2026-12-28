import SwiftUI

/// The first page of the sign-in: what ONVO is or why an account helps, and four ways in.
struct WelcomePage: View {
    let flow: SignInFlow
    let act: SignInActions
    /// Nil on the first start of the app.
    let reason: SignInReason?
    /// Goes on without an account.
    let leave: () -> Void

    @Environment(\.authSurface) private var surface
    @Environment(\.colorScheme) private var scheme
    @State private var contentHeight: CGFloat = 0
    @State private var wordsHeight: CGFloat = 0
    @State private var page: LegalPage?
    @State private var choosesLanguage = false
    @Environment(AppSettings.self) private var settings

    /// The words and the sign come in once, one after the other.
    @State private var isIn = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    poster
                    content
                        // The page slides over the color, like on a profile, and goes on below the edge of the screen.
                        .background { sheet.clipShape(PageEdge.shape).padding(.bottom, -400) }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .frame(minHeight: proxy.size.height)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(alignment: .top) {
                ground
                    .frame(height: max(proxy.size.height - contentHeight, Self.leastPoster) + proxy.safeAreaInsets.top + 2 * PageEdge.radius)
                    .offset(y: -proxy.safeAreaInsets.top)
            }
            .overlay(alignment: .topLeading) {
                // On one line with the menu in the bar. In the bar itself the system makes it small.
                if reason == nil { wordmark.offset(y: -32 - Self.wordmarkHeight / 2) }
            }
        }
        .background(sheet.ignoresSafeArea())
        .toolbar { toolbar }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $page) { SafariView(url: $0.url).ignoresSafeArea() }
        .sheet(isPresented: $choosesLanguage) {
            LanguagePicker(selected: settings.locale) { language in
                settings.setLocale(language)
                Haptics.play(.select)
            }
        }
        .environment(\.openURL, OpenURLAction { url in
            page = LegalPage(path: url.relativeString)
            return .handled
        })
        .onAppear { withOnvoAnimation(.spring(response: 0.9, dampingFraction: 0.86)) { isIn = true } }
    }

    private static let leastPoster: CGFloat = 210
    private static let wordmarkHeight: CGFloat = 54
    private static let belowWords: CGFloat = 26

    /// The page below the poster. On black it is one shade lighter, so that its round edge shows.
    private var sheet: Color { scheme == .dark ? OnvoColor.sheet : surface }

    /// Pale lemon with soft light in it on light, and black without any green on dark. The sign of ONVO is larger than the
    /// screen: a tone of the color there, and here a fine line that light runs along.
    private var ground: some View {
        Group {
            if scheme == .dark {
                Color.black.overlay {
                    RadialGradient(colors: [.white.opacity(0.2), .white.opacity(0.06), .clear], center: UnitPoint(x: 0.9, y: 0), startRadius: 0, endRadius: 420)
                }
            } else {
                LivingShade(tone: .poster)
            }
        }
        // Over the color, and not next to it: the sign is wider than the screen and must not make the color wider.
        .overlay {
            Color.clear.overlay(alignment: .topTrailing) {
                Group {
                    if scheme == .dark {
                        LitSign()
                    } else {
                        OnvoSign().fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.08)], startPoint: .topTrailing, endPoint: .bottomLeading))
                    }
                }
                .frame(width: 560, height: 290)
                .rotationEffect(.degrees(isIn ? -12 : -20))
                // The line stands a little further out than the tone of the light version.
                .offset(x: (isIn ? 196 : 280) + (scheme == .dark ? 79 : 0), y: 58)
            }
            .mask { if scheme == .dark { behindWords } else { Color.black } }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    /// The line and its light step back where the words stand, so that they do not cross the letters.
    private var behindWords: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.36), location: 0.4), .init(color: .black.opacity(0.22), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: wordsHeight + 40)
            Color.black.opacity(0.22).frame(height: Self.belowWords + 2 * PageEdge.radius)
        }
    }

    /// The words stand on the lower end of the color, right above the ways in.
    private var poster: some View {
        VStack(alignment: .leading, spacing: 12) {
            PosterWords(lines: (reason.map { Self.twoLines($0.title, onlyIfLong: true) } ?? Self.twoLines(tr("auth.slider.games.title"))), size: reason == nil ? 64 : 48)
                .foregroundStyle(OnvoColor.text)
            Text(tr(reason == nil ? "auth.slider.games.desc" : "auth.reason.text"))
                .onvoFont(.body)
                .foregroundStyle(OnvoColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
        .opacity(isIn ? 1 : 0)
        .offset(y: isIn ? 0 : 28)
        .padding(.horizontal, OnvoSpacing.page + 4)
        .padding(.bottom, Self.belowWords)
        .frame(maxWidth: AuthLayout.column + 2 * OnvoSpacing.page, minHeight: Self.leastPoster, maxHeight: .infinity, alignment: .bottomLeading)
        .frame(maxWidth: .infinity)
    }

    /// Two short sentences make two lines. Where a language says it in one, the lines are about as long as each other.
    static func twoLines(_ text: String, onlyIfLong: Bool = false) -> [String] {
        if onlyIfLong, text.count < 16 { return [text] }
        let ends = Set(".。।۔、，")
        if let end = text.firstIndex(where: ends.contains), text.index(after: end) < text.endIndex {
            return [String(text[...end]), text[text.index(after: end)...].trimmingCharacters(in: .whitespaces)]
        }
        let middle = text.count / 2, spaces = text.indices.filter { text[$0] == " " }
        guard let space = spaces.min(by: { abs(text.distance(from: text.startIndex, to: $0) - middle) < abs(text.distance(from: text.startIndex, to: $1) - middle) })
        else { return [text] }
        return [String(text[..<space]), String(text[text.index(after: space)...])]
    }

    private var wordmark: some View {
        Image("OnvoWordmark")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(height: Self.wordmarkHeight)
            // The picture has air around the letters. They start where the words start.
            .padding(.leading, OnvoSpacing.page - 1)
            .foregroundStyle(OnvoColor.text)
            .accessibilityLabel(OnvoConfig.Brand.appName)
    }

    private var content: some View {
        VStack(spacing: OnvoSpacing.xl) {
            if let waiting = flow.registration { WaitingRegistration(flow: flow, email: waiting.email) }
            ways
            VStack(spacing: OnvoSpacing.xs) {
                if reason == nil {
                    OnvoButton(tr("auth.welcome.browse"), kind: .plain, action: leave)
                        .opacity(0.5)
                        .disabled(isBusy)
                }
                terms
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, OnvoSpacing.xl)
        .padding(.bottom, OnvoSpacing.md)
        .readableWidth(AuthLayout.column)
        .onvoAnimation(value: flow.registration)
    }

    private var isBusy: Bool { act.running != nil || flow.isBusy }

    private var ways: some View {
        VStack(spacing: 10) {
            way(.apple, .strong)
            way(.google, .wide)
            way(.twitter, .wide)
            WayInButton(title: tr("auth.welcome.email"), look: .wide, isRunning: false) {
                flow.path = [.identifier]
            } mark: {
                Icon(.personCircle, size: 22)
            }
            .opacity(act.running == nil ? 1 : 0.42)
        }
        .disabled(isBusy)
    }

    private func way(_ provider: SignInProvider, _ look: WayInLook) -> some View {
        ProviderButton(provider: provider, look: look, isRunning: act.running == provider) {
            act.start(provider)
        }
        .opacity(act.running == nil || act.running == provider ? 1 : 0.42)
    }

    /// The links in the text are paths on our site.
    private var terms: some View {
        let text = (try? AttributedString(markdown: tr("auth.welcome.terms"), baseURL: OnvoConfig.webBaseURL))
            ?? AttributedString(tr("auth.menu.terms"))
        return Text(text)
            .onvoFont(.caption)
            .foregroundStyle(OnvoColor.textSecondary)
            .tint(OnvoColor.text)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, OnvoSpacing.sm)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if reason != nil {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: leave) { Image(onvo: .close) }.accessibilityLabel(tr("common.close")).tint(OnvoColor.text)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Section {
                    Button { choosesLanguage = true } label: {
                        Label(tr("appearance.language"), onvo: .globe)
                        Text(verbatim: settings.locale.name)
                    }
                    Menu {
                        Picker(tr("appearance.theme"), selection: Binding { settings.theme } set: { settings.setTheme($0) }) {
                            ForEach([ThemeChoice.light, .dark, .system], id: \.self) { Text(tr("appearance.\($0.rawValue)")).tag($0) }
                        }
                    } label: {
                        Label(tr("appearance.theme"), onvo: scheme == .dark ? .moon : .sun)
                        Text(tr("appearance.\(settings.theme.rawValue)"))
                    }
                }
                Button { page = .terms } label: { Label(tr("auth.menu.terms"), onvo: .document) }
                Button { page = .privacy } label: { Label(tr("auth.menu.privacy"), onvo: .shield) }
                Button(action: SupportMail.write) { Label(tr("auth.menu.support"), onvo: .support) }
            } label: {
                Image(onvo: .more)
            }
            .accessibilityLabel(tr("auth.menu.title"))
            .tint(OnvoColor.text)
        }
    }
}

/// The sign as a fine line, along which light wanders.
private struct LitSign: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 1.2 : timeline.date.timeIntervalSinceReferenceDate
            let place = (time / 7).truncatingRemainder(dividingBy: 1) * 2.2 - 0.6
            ZStack {
                OnvoSign().fill(LinearGradient(colors: [.white.opacity(0.07), .white.opacity(0.01)], startPoint: .topTrailing, endPoint: .bottomLeading))
                OnvoSign().stroke(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.08)], startPoint: .topTrailing, endPoint: .bottomLeading), lineWidth: 1)
                OnvoSign().stroke(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.5), .init(color: .clear, location: 1)],
                                                 startPoint: UnitPoint(x: place - 0.16, y: 0.3), endPoint: UnitPoint(x: place + 0.16, y: 0.7)), lineWidth: 1.6)
            }
        }
    }
}

/// A page of our site that opens over the sign-in.
private struct LegalPage: Identifiable {
    let url: URL
    var id: URL { url }

    init(path: String) { url = URL(string: path, relativeTo: OnvoConfig.webBaseURL)?.absoluteURL ?? OnvoConfig.webBaseURL }

    static let terms = LegalPage(path: "/terms")
    static let privacy = LegalPage(path: "/privacy")
}

/// The app was closed while a code was on its way.
private struct WaitingRegistration: View {
    let flow: SignInFlow
    let email: String

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("auth.resume.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text(tr("auth.resume.text", ["email": email])).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            // Side by side, or below each other when the words are too long for that.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: OnvoSpacing.sm) { buttons }
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) { buttons }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .background(OnvoColor.accentSoft, in: RoundedRectangle.onvo(OnvoRadius.card))
        .transition(.opacity)
    }

    @ViewBuilder
    private var buttons: some View {
        OnvoButton(tr("auth.resume.action"), action: flow.resume)
        OnvoButton(tr("auth.resume.discard"), kind: .plain, action: flow.discard)
    }
}
