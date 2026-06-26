import Foundation
import SwiftData

/// One subscription on the map. The signature value is `nextRenewal`: L'Abonné pings you the
/// day BEFORE it, so a silent annual auto-renew never sneaks a charge past you. Stored locally
/// (SwiftData, no CloudKit) — your money map stays private.
@Model
final class Subscription {
    /// Stable id used to key the per-subscription renewal-eve notification request.
    @Attribute(.unique) var id: UUID

    /// Display name: "Netflix", "iCloud+", "Le Devoir".
    var name: String
    /// The amount charged each `cadence` period, in `currency`.
    var amount: Double
    /// ISO 4217 currency code. Default CAD.
    var currency: String
    /// Raw cadence value (stored as String for SwiftData friendliness; see `cadence`).
    var cadenceRaw: String
    /// The next date this subscription renews / charges. The day before is when we ping.
    var nextRenewal: Date

    /// Optional free-text category ("Streaming", "Logiciels", "Nouvelles").
    var category: String?
    /// Optional note on how painful it is to cancel ("appeler le 1-800, file d'attente").
    var cancelNote: String?
    /// Optional URL to the cancellation page, tappable from the detail screen.
    var cancelURLString: String?

    /// When `true`, the subscription is cancelled: it stops counting toward live totals and
    /// stops pinging, but we keep it to tally money saved.
    var isCancelled: Bool
    /// When it was marked cancelled, for the "argent épargné depuis" line.
    var cancelledAt: Date?

    /// Whether the user wants a renewal-eve reminder for this one (on by default).
    var remindEve: Bool

    /// Bookkeeping.
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        amount: Double,
        currency: String = "CAD",
        cadence: Cadence = .monthly,
        nextRenewal: Date,
        category: String? = nil,
        cancelNote: String? = nil,
        cancelURLString: String? = nil,
        isCancelled: Bool = false,
        cancelledAt: Date? = nil,
        remindEve: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.currency = currency
        self.cadenceRaw = cadence.rawValue
        self.nextRenewal = nextRenewal
        self.category = category
        self.cancelNote = cancelNote
        self.cancelURLString = cancelURLString
        self.isCancelled = isCancelled
        self.cancelledAt = cancelledAt
        self.remindEve = remindEve
        self.createdAt = createdAt
    }

    // MARK: - Derived

    var cadence: Cadence {
        get { Cadence(rawValue: cadenceRaw) ?? .monthly }
        set { cadenceRaw = newValue.rawValue }
    }

    /// True monthly-equivalent cost: a $199/yr plan is ~$16.58/mo here, so it can be compared
    /// honestly against a $16.99/mo one.
    var monthlyEquivalent: Double {
        amount * cadence.occurrencesPerYear / 12.0
    }

    /// True annual cost: what this line actually drains from you over a year.
    var annualEquivalent: Double {
        amount * cadence.occurrencesPerYear
    }

    /// The day we should fire the reminder: one day before the renewal, at 9:00 local.
    var reminderDate: Date? {
        let cal = Calendar.current
        guard let eve = cal.date(byAdding: .day, value: -1, to: nextRenewal) else { return nil }
        return cal.date(bySettingHour: 9, minute: 0, second: 0, of: eve)
    }

    /// A parsed cancel URL, if any and valid.
    var cancelURL: URL? {
        guard let s = cancelURLString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !s.isEmpty else { return nil }
        if let url = URL(string: s), url.scheme != nil { return url }
        return URL(string: "https://\(s)")
    }

    /// Days from now until the next renewal (negative if past-due). Used for the timeline.
    var daysUntilRenewal: Int {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let target = cal.startOfDay(for: nextRenewal)
        return cal.dateComponents([.day], from: start, to: target).day ?? 0
    }

    // MARK: - Roll forward

    /// Advance `nextRenewal` by exactly enough whole periods so it lands today or later.
    /// Returns `true` if the date actually moved. Called on app launch so a renewal that has
    /// already passed (because you didn't cancel) rolls to the next cycle — and the eve
    /// reminder gets rescheduled for the new date.
    @discardableResult
    func rollForwardIfPast(now: Date = Date()) -> Bool {
        guard !isCancelled else { return false }
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        guard cal.startOfDay(for: nextRenewal) < today else { return false }

        let (component, step) = cadence.rollComponent
        var candidate = nextRenewal
        var guardCount = 0
        while cal.startOfDay(for: candidate) < today, guardCount < 600 {
            guard let next = cal.date(byAdding: component, value: step, to: candidate) else { break }
            candidate = next
            guardCount += 1
        }
        nextRenewal = candidate
        return true
    }
}
