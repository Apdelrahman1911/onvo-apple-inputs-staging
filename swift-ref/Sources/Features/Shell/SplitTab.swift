import SwiftUI

/// One tab on an iPad. Wide windows show the list and the chosen page side by side, narrow ones
/// the same stack as a phone. The list is the same view in both, so it keeps its place and
/// everything typed into it when the window changes its size.
///
/// Two stacks and no `NavigationSplitView`, whose own collapsed state would have to agree with
/// the router: here the path of the tab is the only truth in every width.
struct SplitTab<Root: View>: View {
    let tab: AppTab
    let widths: SplitWidths?
    @Bindable var stack: AppRouter.Stack
    @ViewBuilder var root: () -> Root
    @Environment(AppRouter.self) private var router
    @Environment(\.horizontalSizeClass) private var width
    @Namespace private var covers

    var body: some View {
        let list = router.splits(tab) ? widths?.list : nil
        HStack(spacing: 0) {
            NavigationStack(path: list == nil ? $stack.path : listPath) {
                root().onvoDestinations()
            }
            .environment(\.coverNamespace, covers)
            // Rows and cards look like on a phone, because the column is as wide as one.
            .environment(\.horizontalSizeClass, list == nil ? width : .compact)
            .frame(width: list)
            if list != nil {
                Rectangle().fill(OnvoColor.hairline).frame(width: 0.5).ignoresSafeArea().accessibilityHidden(true)
                SplitPage(tab: tab, stack: stack)
                    .environment(\.horizontalSizeClass, widths?.isPageNarrow == true ? .compact : width)
            }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .nowPlayingInset()
    }

    private var listPath: Binding<[Route]> {
        Binding(get: { stack.list }, set: { stack.listMoved(to: $0) })
    }
}

/// The page beside a list, with a stack of its own.
private struct SplitPage: View {
    let tab: AppTab
    let stack: AppRouter.Stack
    @Namespace private var covers

    var body: some View {
        let first = stack.detail.first
        NavigationStack(path: above) {
            Group {
                if let first { RouteView(route: first) } else { nothing }
            }
            .onvoDestinations()
        }
        .environment(\.coverNamespace, covers)
        // Another choice is another page, with nothing left of the last one.
        .id(first?.page)
    }

    private var above: Binding<[Route]> {
        let page = stack.detail.first?.page
        return Binding(get: { Array(stack.detail.dropFirst()) }, set: {
            // A page that is going away can still report its last state.
            if stack.detail.first?.page == page { stack.detailMoved(to: $0) }
        })
    }

    private var nothing: some View {
        let isChats = stack.list.last == .buildChats
        return EmptyState(art: tab == .inbox || isChats ? .inbox : .games,
                          title: tr(tab == .inbox ? "inbox.list.select" : isChats ? "build.chats.select" : "shell.split.build"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OnvoColor.canvas.ignoresSafeArea())
    }
}

extension View {
    /// Where a composer takes the place of the tabs. Tabs at the top of an iPad are not in its way.
    func composerReplacesTabs() -> some View { modifier(ComposerOverTabs()) }
}

private struct ComposerOverTabs: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(\.horizontalSizeClass) private var width

    func body(content: Content) -> some View {
        content.toolbar(keepsTabs ? .automatic : .hidden, for: .tabBar)
    }

    private var keepsTabs: Bool {
        router.isWide || (width == .regular && UIDevice.current.userInterfaceIdiom == .pad)
    }
}
