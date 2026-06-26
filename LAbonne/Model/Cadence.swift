import Foundation

/// How often a subscription bills. The whole point of L'Abonné is comparing apples to apples,
/// so every cadence knows how to normalize itself to a true monthly-equivalent and annual cost.
enum Cadence: String, Codable, CaseIterable, Identifiable {
    case monthly
    case quarterly
    case yearly

    var id: String { rawValue }

    /// How many times per year this cadence bills. The basis for all normalization.
    var occurrencesPerYear: Double {
        switch self {
        case .monthly:   return 12
        case .quarterly: return 4
        case .yearly:    return 1
        }
    }

    /// The `Calendar.Component` and step used to roll a renewal date forward one period.
    var rollComponent: (Calendar.Component, Int) {
        switch self {
        case .monthly:   return (.month, 1)
        case .quarterly: return (.month, 3)
        case .yearly:    return (.year, 1)
        }
    }

    /// FR-first label for the cadence ("par mois", "par trimestre", "par année").
    func label(_ lang: AppLang) -> String {
        switch (self, lang) {
        case (.monthly, .fr):   return "par mois"
        case (.quarterly, .fr): return "par trimestre"
        case (.yearly, .fr):    return "par année"
        case (.monthly, .en):   return "per month"
        case (.quarterly, .en): return "per quarter"
        case (.yearly, .en):    return "per year"
        }
    }

    /// A short noun for the cadence ("mensuel", "trimestriel", "annuel").
    func adjective(_ lang: AppLang) -> String {
        switch (self, lang) {
        case (.monthly, .fr):   return "Mensuel"
        case (.quarterly, .fr): return "Trimestriel"
        case (.yearly, .fr):    return "Annuel"
        case (.monthly, .en):   return "Monthly"
        case (.quarterly, .en): return "Quarterly"
        case (.yearly, .en):    return "Yearly"
        }
    }

    /// Parse a loose cadence string (what Claude vision might return) into a Cadence.
    /// Recognizes EN + FR words and a few synonyms; defaults to monthly when unsure.
    static func parse(_ raw: String?) -> Cadence {
        guard let raw = raw?.lowercased() else { return .monthly }
        if raw.contains("year") || raw.contains("annu") || raw.contains("an") && !raw.contains("man") {
            // "yearly", "annual", "annuel", "/an", "per year"
            if raw.contains("quarter") || raw.contains("trim") { return .quarterly }
            return .yearly
        }
        if raw.contains("quarter") || raw.contains("trim") || raw.contains("3 month") || raw.contains("3 mois") {
            return .quarterly
        }
        return .monthly
    }
}
