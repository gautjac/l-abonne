import XCTest
@testable import LAbonne

/// Pure-logic tests for the money math (cadence normalization, true totals), the renewal
/// roll-forward, receipt-amount parsing, and the forced-tool-use decoding shape.
final class LAbonneTests: XCTestCase {

    // MARK: Cadence normalization

    func testMonthlyEquivalentNormalizesYearly() {
        let yearly = Subscription(name: "Adobe", amount: 199.99, cadence: .yearly,
                                  nextRenewal: Date())
        // 199.99 / 12 ≈ 16.666
        XCTAssertEqual(yearly.monthlyEquivalent, 199.99 / 12.0, accuracy: 0.0001)
        XCTAssertEqual(yearly.annualEquivalent, 199.99, accuracy: 0.0001)
    }

    func testQuarterlyNormalizes() {
        let q = Subscription(name: "X", amount: 30, cadence: .quarterly, nextRenewal: Date())
        XCTAssertEqual(q.annualEquivalent, 120, accuracy: 0.0001)   // 4 × 30
        XCTAssertEqual(q.monthlyEquivalent, 10, accuracy: 0.0001)   // 120 / 12
    }

    func testMonthlyIsItself() {
        let m = Subscription(name: "Netflix", amount: 16.99, cadence: .monthly, nextRenewal: Date())
        XCTAssertEqual(m.monthlyEquivalent, 16.99, accuracy: 0.0001)
        XCTAssertEqual(m.annualEquivalent, 16.99 * 12, accuracy: 0.0001)
    }

    // MARK: Dashboard totals

    func testTotalsGroupByCurrencyAndSortByAnnual() {
        let subs = [
            Subscription(name: "Netflix", amount: 16.99, currency: "CAD", cadence: .monthly, nextRenewal: Date()),
            Subscription(name: "Adobe", amount: 600, currency: "USD", cadence: .yearly, nextRenewal: Date()),
            Subscription(name: "Spotify", amount: 11.99, currency: "CAD", cadence: .monthly, nextRenewal: Date()),
        ]
        let totals = Dashboard.totals(subs)
        XCTAssertEqual(totals.count, 2)
        // USD (600/yr) should sort ahead of CAD (~347/yr).
        XCTAssertEqual(totals.first?.currency, "USD")
        let cad = totals.first(where: { $0.currency == "CAD" })
        XCTAssertEqual(cad?.count, 2)
        XCTAssertEqual(cad?.annual ?? 0, (16.99 + 11.99) * 12, accuracy: 0.001)
    }

    func testCancelledExcludedFromActiveTotals() {
        let live = Subscription(name: "Live", amount: 10, currency: "CAD", cadence: .monthly, nextRenewal: Date())
        let dead = Subscription(name: "Dead", amount: 99, currency: "CAD", cadence: .yearly,
                                nextRenewal: Date(), isCancelled: true)
        let subs = [live, dead]
        XCTAssertEqual(Dashboard.annualBurn(subs, currency: "CAD"), 120, accuracy: 0.001)
        XCTAssertEqual(Dashboard.annualSaved(subs, currency: "CAD"), 99, accuracy: 0.001)
    }

    func testRankingByTrueCost() {
        let cheapMonthly = Subscription(name: "Cheap", amount: 5, cadence: .monthly, nextRenewal: Date()) // 60/yr
        let pricyYearly = Subscription(name: "Pricy", amount: 120, cadence: .yearly, nextRenewal: Date())  // 120/yr
        let ranked = Dashboard.byTrueCost([cheapMonthly, pricyYearly])
        XCTAssertEqual(ranked.first?.name, "Pricy")
    }

    // MARK: Roll forward

    func testRollForwardPastMonthly() {
        let cal = Calendar.current
        let past = cal.date(byAdding: .day, value: -40, to: Date())!
        let sub = Subscription(name: "X", amount: 10, cadence: .monthly, nextRenewal: past)
        let moved = sub.rollForwardIfPast()
        XCTAssertTrue(moved)
        XCTAssertGreaterThanOrEqual(cal.startOfDay(for: sub.nextRenewal),
                                    cal.startOfDay(for: Date()))
    }

    func testRollForwardDoesNotTouchFuture() {
        let future = Calendar.current.date(byAdding: .day, value: 10, to: Date())!
        let sub = Subscription(name: "X", amount: 10, cadence: .yearly, nextRenewal: future)
        XCTAssertFalse(sub.rollForwardIfPast())
    }

    func testRollForwardSkipsCancelled() {
        let past = Calendar.current.date(byAdding: .day, value: -400, to: Date())!
        let sub = Subscription(name: "X", amount: 10, cadence: .yearly, nextRenewal: past, isCancelled: true)
        XCTAssertFalse(sub.rollForwardIfPast())
    }

    // MARK: Reminder date

    func testReminderIsDayBeforeAtNine() throws {
        let cal = Calendar.current
        let renewal = cal.date(from: DateComponents(year: 2030, month: 6, day: 15))!
        let sub = Subscription(name: "X", amount: 1, cadence: .monthly, nextRenewal: renewal)
        let reminder = try XCTUnwrap(sub.reminderDate)
        let comps = cal.dateComponents([.year, .month, .day, .hour], from: reminder)
        XCTAssertEqual(comps.day, 14)
        XCTAssertEqual(comps.month, 6)
        XCTAssertEqual(comps.hour, 9)
    }

    // MARK: Cadence parsing

    func testCadenceParse() {
        XCTAssertEqual(Cadence.parse("yearly"), .yearly)
        XCTAssertEqual(Cadence.parse("annuel"), .yearly)
        XCTAssertEqual(Cadence.parse("per month"), .monthly)
        XCTAssertEqual(Cadence.parse("trimestriel"), .quarterly)
        XCTAssertEqual(Cadence.parse("quarterly"), .quarterly)
        XCTAssertEqual(Cadence.parse(nil), .monthly)
    }

    // MARK: Receipt amount parsing

    func testParseAmountFrenchComma() {
        XCTAssertEqual(ReceiptReading.parseAmount("16,99 $"), 16.99, accuracy: 0.001)
    }

    func testParseAmountUSDThousands() {
        XCTAssertEqual(ReceiptReading.parseAmount("$1,299.00"), 1299.00, accuracy: 0.001)
    }

    func testParseAmountEuroMixed() {
        XCTAssertEqual(ReceiptReading.parseAmount("1.299,50 €"), 1299.50, accuracy: 0.001)
    }

    func testParseAmountPlain() {
        XCTAssertEqual(ReceiptReading.parseAmount("9.99"), 9.99, accuracy: 0.001)
    }

    // MARK: Receipt reading decode (forced tool_use payload shape)

    func testReceiptReadingDecodesFromToolInput() throws {
        let json = """
        {
          "service": "Netflix",
          "amount": 16.99,
          "currency": "CAD",
          "cadence": "monthly",
          "nextRenewal": "2030-06-15",
          "category": "Streaming"
        }
        """.data(using: .utf8)!
        let reading = try JSONDecoder().decode(ReceiptReading.self, from: json)
        XCTAssertEqual(reading.service, "Netflix")
        XCTAssertEqual(reading.amount, 16.99, accuracy: 0.001)
        XCTAssertEqual(reading.currency, "CAD")
        XCTAssertEqual(reading.cadence, "monthly")
        XCTAssertNotNil(reading.renewalDate)
    }

    func testReceiptReadingToleratesStringAmountAndMissingFields() throws {
        let json = """
        { "service": "Spotify", "amount": "11,99", "cadence": "yearly" }
        """.data(using: .utf8)!
        let reading = try JSONDecoder().decode(ReceiptReading.self, from: json)
        XCTAssertEqual(reading.service, "Spotify")
        XCTAssertEqual(reading.amount, 11.99, accuracy: 0.001)
        XCTAssertEqual(reading.currency, "")          // missing → empty
        XCTAssertEqual(reading.cadence, "yearly")
        XCTAssertNil(reading.renewalDate)             // blank → nil
    }

    // MARK: Draft application

    func testDraftAppliesReadingWithoutClobberingBlanks() {
        var draft = SubscriptionDraft()
        draft.name = "Existing"
        let reading = ReceiptReading(service: "", amount: 0, currency: "USD",
                                     cadence: "yearly", nextRenewal: "", category: "Logiciels")
        draft.apply(reading)
        XCTAssertEqual(draft.name, "Existing")        // empty service didn't overwrite
        XCTAssertEqual(draft.currency, "USD")
        XCTAssertEqual(draft.cadence, .yearly)
        XCTAssertEqual(draft.category, "Logiciels")
    }

    func testDraftValidity() {
        var draft = SubscriptionDraft()
        XCTAssertFalse(draft.isValid)
        draft.name = "Netflix"
        draft.amountText = "16,99"
        XCTAssertTrue(draft.isValid)
        XCTAssertEqual(draft.amount, 16.99, accuracy: 0.001)
    }
}
