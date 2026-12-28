#if DEBUG
import SwiftUI

/// Every shared component in realistic states, for looking at the design and for captures.
/// `ComponentGallery(page: .status)` opens one page, `ComponentGallery()` starts with the first.
struct ComponentGallery: View {
    enum Page: String, CaseIterable, Identifiable {
        case controls, structure, status, inputs, ratings, toasts, empty, errors

        var id: Self { self }

        @MainActor var title: String {
            switch self {
            case .controls: sample("Controls", "عناصر التحكم")
            case .structure: sample("Structure", "البنية")
            case .status: sample("Status", "الحالات")
            case .inputs: sample("Inputs", "الحقول")
            case .ratings: sample("Ratings", "التقييمات")
            case .toasts: sample("Toasts", "التنبيهات")
            case .empty: sample("Empty", "الصفحات الفارغة")
            case .errors: sample("Errors", "الأخطاء")
            }
        }
    }

    @State private var page: Page

    init(page: Page = .controls) { _page = State(initialValue: page) }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                Section {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, OnvoSpacing.lg)
                } header: {
                    ChipBar(selection: $page, choices: Page.allCases.map { Choice($0, $0.title) }).pinnedHeader()
                }
            }
        }
        .background(OnvoColor.canvas)
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .controls: ControlsPage()
        case .structure: StructurePage()
        case .status: StatusPage()
        case .inputs: InputsPage()
        case .ratings: RatingsPage()
        case .toasts: ToastsPage()
        case .empty: EmptyPage()
        case .errors: ErrorsPage()
        }
    }
}

/// Sample words for the gallery only. The app's own words are in the string tables.
@MainActor func sample(_ english: String, _ arabic: String) -> String {
    L.shared.locale == .ar ? arabic : english
}

/// A titled group of examples.
struct GalleryGroup<Content: View>: View {
    private let title: String
    private let inset: CGFloat
    private let content: Content

    /// - Parameter inset: zero for components that bring the page margin themselves.
    init(_ title: String, inset: CGFloat = OnvoSpacing.page, @ViewBuilder content: () -> Content) {
        self.title = title
        self.inset = inset
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Text(verbatim: title)
                .onvoFont(.caption)
                .foregroundStyle(OnvoColor.textTertiary)
                .padding(.horizontal, OnvoSpacing.page - inset)
            content
        }
        .padding(.horizontal, inset)
        .padding(.bottom, OnvoSpacing.section)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
