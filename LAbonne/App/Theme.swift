import SwiftUI

/// L'Abonné's visual identity: a warm, ledger-like palette — burnt amber and ink on a paper
/// cream, the colour of a kept receipt — set against a confident serif display face for the
/// big money numbers and a clean rounded sans for the rest. Distinct from the other Atelier
/// apps: this one should feel like an honest accountant's notebook.
enum Theme {
    // MARK: Palette (resolved in code so we don't depend on a full asset catalog of colorsets)

    /// Paper-cream background — warm, low-glare, like aged receipt stock.
    static let paper       = Color(hex: 0xF7F1E6)
    /// A slightly deeper card surface that sits on the paper.
    static let card        = Color(hex: 0xFFFBF3)
    /// Ink — the primary text colour, a warm near-black.
    static let ink         = Color(hex: 0x2B2622)
    /// Muted ink for secondary text.
    static let inkSoft     = Color(hex: 0x7A7066)
    /// Signature burnt amber — accents, the big number, the "spend" energy.
    static let amber       = Color(hex: 0xC8541B)
    /// A deeper rust for pressed / emphasis states.
    static let rust        = Color(hex: 0x9A3B12)
    /// Sage green for the "saved" / good-news tally.
    static let sage        = Color(hex: 0x4E7C59)
    /// A warm gold for upcoming-soon urgency.
    static let gold        = Color(hex: 0xB8860B)
    /// Hairline / divider.
    static let hairline    = Color(hex: 0xE3D9C7)

    // MARK: Type

    /// The display serif for headline money figures. Falls back gracefully if unavailable.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }

    /// The workhorse rounded sans for body and controls.
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    // MARK: Urgency colour for a renewal that's N days out.

    static func urgencyColor(days: Int) -> Color {
        switch days {
        case ..<0:  return rust        // past due
        case 0...2: return amber       // imminent
        case 3...7: return gold        // this week
        default:    return inkSoft
        }
    }
}

extension Color {
    /// Build a Color from a 0xRRGGBB integer.
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}
