import Foundation

/// The app's working language for AI prose, notification copy, and number formatting.
/// FR-first: defaults to French unless the device's preferred language is English.
enum AppLang: String {
    case fr
    case en

    static var current: AppLang {
        let pref = Locale.preferredLanguages.first ?? "fr"
        return pref.lowercased().hasPrefix("en") ? .en : .fr
    }

    /// A `Locale` to format currency/dates with, matching the chosen language.
    var locale: Locale {
        switch self {
        case .fr: return Locale(identifier: "fr_CA")
        case .en: return Locale(identifier: "en_CA")
        }
    }
}
