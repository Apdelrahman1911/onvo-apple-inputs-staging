import SwiftUI

extension Category {
    var icon: OnvoIcon {
        switch self {
        case .gaming: .games
        case .technology: .computer
        case .businessFinance: .trendUp
        case .health: .heart
        case .entertainment: .film
        case .sports: .trophy
        case .food: .flame
        case .education: .book
        case .science: .rocket
        case .artsDesign: .palette
        case .travel: .globe
        case .lifestyle: .sun
        }
    }

    @MainActor var title: String { tr("topic.\(rawValue)") }
}
