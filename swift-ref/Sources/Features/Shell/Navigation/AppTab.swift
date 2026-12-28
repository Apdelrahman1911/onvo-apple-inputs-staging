import Foundation

/// The five places of the tab bar, in order.
enum AppTab: String, CaseIterable, Hashable, Identifiable {
    case home, games, build, inbox, you

    var id: String { rawValue }
    var title: String { "shell.tab." + rawValue }
}

