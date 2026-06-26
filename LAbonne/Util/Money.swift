import Foundation

/// Currency formatting helpers. L'Abonné is multi-currency (default CAD) but never converts —
/// each subscription is shown in its own currency, and the dashboard totals are computed per
/// currency so we never silently fake an exchange rate.
enum Money {
    /// Format an amount in a given ISO currency code, FR-first.
    /// "16,99 $" for CAD in French; "$16.99" in English; "12,00 €" for EUR.
    static func format(_ amount: Double, currency: String, lang: AppLang = .current) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        formatter.locale = lang.locale
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2
        return formatter.string(from: NSNumber(value: amount))
            ?? "\(String(format: "%.2f", amount)) \(currency)"
    }

    /// A compact amount with no fraction when round ("199 $/an"), for dense list rows.
    static func formatCompact(_ amount: Double, currency: String, lang: AppLang = .current) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        formatter.locale = lang.locale
        let isRound = amount == amount.rounded()
        formatter.maximumFractionDigits = isRound ? 0 : 2
        formatter.minimumFractionDigits = isRound ? 0 : 2
        return formatter.string(from: NSNumber(value: amount))
            ?? "\(String(format: "%.2f", amount)) \(currency)"
    }

    /// The set of currencies offered in the picker. CAD first (default), then the common ones.
    static let common: [String] = ["CAD", "USD", "EUR", "GBP", "CHF", "JPY", "AUD", "MXN"]

    /// A symbol-ish hint for the picker label.
    static func symbol(_ currency: String) -> String {
        switch currency {
        case "CAD", "USD", "AUD", "MXN": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "CHF": return "CHF"
        case "JPY": return "¥"
        default:    return currency
        }
    }
}
