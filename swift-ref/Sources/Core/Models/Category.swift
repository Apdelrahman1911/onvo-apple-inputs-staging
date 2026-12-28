import Foundation

/// What a post is about. The server knows all of these and `general`; the app offers only
/// `featured`.
enum Category: String, Codable, Sendable, CaseIterable, Identifiable {
    case technology
    case businessFinance = "business_finance"
    case health
    case education
    case entertainment
    case sports
    case science
    case artsDesign = "arts_design"
    case food
    case travel
    case gaming
    case lifestyle

    var id: String { rawValue }

    /// Old English name. Screens use the localized `topic.*` texts.
    var label: String {
        switch self {
        case .technology: return "Technology"
        case .businessFinance: return "Business & Finance"
        case .health: return "Health"
        case .education: return "Education"
        case .entertainment: return "Entertainment"
        case .sports: return "Sports"
        case .science: return "Science"
        case .artsDesign: return "Arts & Design"
        case .food: return "Food"
        case .travel: return "Travel"
        case .gaming: return "Gaming"
        case .lifestyle: return "Lifestyle"
        }
    }

    /// Old SF Symbol of the discover chips.
    var symbol: String {
        switch self {
        case .technology: return "cpu"
        case .businessFinance: return "chart.line.uptrend.xyaxis"
        case .health: return "heart"
        case .education: return "graduationcap"
        case .entertainment: return "film"
        case .sports: return "sportscourt"
        case .science: return "atom"
        case .artsDesign: return "paintpalette"
        case .food: return "fork.knife"
        case .travel: return "airplane"
        case .gaming: return "gamecontroller"
        case .lifestyle: return "leaf"
        }
    }

    static let featured: [Category] = [
        .gaming, .technology, .businessFinance, .health, .entertainment, .sports, .food,
    ]
}
