import Foundation

/// Industry taxonomy (onvo has NO hashtags — discovery is category-based).
/// The full list is the internal classification taxonomy; the UI surfaces only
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

    /// English label (Arabic comes from the localized `discover.*` keys).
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

    /// SF Symbol used on Discover chips.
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

    /// Curated, user-facing subset (Discover, interests). Keep small.
    static let featured: [Category] = [
        .technology, .businessFinance, .health, .entertainment, .sports, .food,
    ]
}
