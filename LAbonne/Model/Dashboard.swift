import Foundation

/// A per-currency rollup of what you actually spend on subscriptions. Because L'Abonné never
/// invents an exchange rate, totals are kept separate by currency — if everything is CAD you
/// see one block; mix in a USD plan and it gets its own honest line.
struct CurrencyTotal: Identifiable {
    var currency: String
    var monthly: Double
    var annual: Double
    var count: Int
    var id: String { currency }
}

/// One entry on the "ce qui s'en vient" timeline.
struct UpcomingRenewal: Identifiable {
    var subscription: Subscription
    var id: UUID { subscription.id }
    var date: Date { subscription.nextRenewal }
    var days: Int { subscription.daysUntilRenewal }
}

/// Pure functions that turn a list of subscriptions into the dashboard's numbers. Kept free of
/// SwiftUI / SwiftData so the cadence-normalization math is unit-testable.
enum Dashboard {
    /// Active (non-cancelled) subscriptions only — what's actually draining money.
    static func active(_ subs: [Subscription]) -> [Subscription] {
        subs.filter { !$0.isCancelled }
    }

    /// Normalized totals grouped by currency, each sorted-stable. Most-expensive currency first.
    static func totals(_ subs: [Subscription]) -> [CurrencyTotal] {
        let live = active(subs)
        var byCurrency: [String: (monthly: Double, annual: Double, count: Int)] = [:]
        for s in live {
            var entry = byCurrency[s.currency] ?? (0, 0, 0)
            entry.monthly += s.monthlyEquivalent
            entry.annual += s.annualEquivalent
            entry.count += 1
            byCurrency[s.currency] = entry
        }
        return byCurrency
            .map { CurrencyTotal(currency: $0.key, monthly: $0.value.monthly, annual: $0.value.annual, count: $0.value.count) }
            .sorted { $0.annual > $1.annual }
    }

    /// Active subscriptions sorted by true annual cost (the real cost ranking the brief asks
    /// for), most expensive first.
    static func byTrueCost(_ subs: [Subscription]) -> [Subscription] {
        active(subs).sorted { $0.annualEquivalent > $1.annualEquivalent }
    }

    /// Upcoming renewals within `withinDays`, soonest first. Past-due (negative days) are kept
    /// so a missed renewal still shows until it's rolled forward.
    static func upcoming(_ subs: [Subscription], withinDays: Int = 60) -> [UpcomingRenewal] {
        active(subs)
            .filter { $0.daysUntilRenewal <= withinDays }
            .sorted { $0.nextRenewal < $1.nextRenewal }
            .map { UpcomingRenewal(subscription: $0) }
    }

    /// The single big number for a currency: dollars per year on subscriptions.
    static func annualBurn(_ subs: [Subscription], currency: String) -> Double {
        active(subs).filter { $0.currency == currency }.reduce(0) { $0 + $1.annualEquivalent }
    }

    /// Money saved by cancellations: for each cancelled sub, the annual cost we no longer pay.
    /// A motivating tally of what killing auto-renewals has bought back.
    static func annualSaved(_ subs: [Subscription], currency: String) -> Double {
        subs.filter { $0.isCancelled && $0.currency == currency }
            .reduce(0) { $0 + $1.annualEquivalent }
    }

    /// Every currency present across active + cancelled subs, CAD-first then alphabetical.
    static func currenciesPresent(_ subs: [Subscription]) -> [String] {
        let set = Set(subs.map { $0.currency })
        return set.sorted { a, b in
            if a == "CAD" { return true }
            if b == "CAD" { return false }
            return a < b
        }
    }

    /// Distinct non-empty categories across active subs, alphabetical. For the filter chips.
    static func categories(_ subs: [Subscription]) -> [String] {
        let set = Set(active(subs).compactMap { cat -> String? in
            let c = cat.category?.trimmingCharacters(in: .whitespaces)
            return (c?.isEmpty == false) ? c : nil
        })
        return set.sorted()
    }
}
