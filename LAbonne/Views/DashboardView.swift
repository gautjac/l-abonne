import SwiftUI
import SwiftData

/// The money map. The hero is the big number — what you actually burn per year on
/// subscriptions — then per-currency monthly/annual totals, the "ce qui s'en vient" timeline,
/// the true-cost ranking, and the money-saved tally from cancellations.
struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Subscription.nextRenewal, order: .forward) private var subs: [Subscription]
    @Binding var showingAdd: Bool

    @State private var showingSettings = false
    private let lang = AppLang.current

    private var totals: [CurrencyTotal] { Dashboard.totals(subs) }
    private var upcoming: [UpcomingRenewal] { Dashboard.upcoming(subs, withinDays: 60) }
    private var ranked: [Subscription] { Dashboard.byTrueCost(subs) }
    private var currencies: [String] { Dashboard.currenciesPresent(subs) }

    var body: some View {
        NavigationStack {
            ScrollView {
                if Dashboard.active(subs).isEmpty && subs.isEmpty {
                    EmptyDashboard(showingAdd: $showingAdd)
                        .padding(.top, 60)
                } else {
                    VStack(spacing: 22) {
                        heroBlock
                        if totals.count > 1 { currencyBreakdown }
                        if !upcoming.isEmpty { timelineBlock }
                        if !ranked.isEmpty { rankingBlock }
                        savedBlock
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
            }
            .background(Theme.paper.ignoresSafeArea())
            .navigationTitle("L'Abonné")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                        .tint(Theme.ink)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showingAdd = true } label: { Image(systemName: "plus.circle.fill") }
                        .tint(Theme.amber)
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
        }
    }

    // MARK: Hero — the big annual burn (primary currency)

    private var heroBlock: some View {
        let primary = totals.first
        return VStack(spacing: 6) {
            Text(lang == .fr ? "CE QUE TU DÉPENSES PAR ANNÉE" : "WHAT YOU SPEND PER YEAR")
                .font(Theme.body(12, weight: .semibold))
                .tracking(1.5)
                .foregroundStyle(Theme.inkSoft)
            if let primary {
                Text(Money.format(primary.annual, currency: primary.currency, lang: lang))
                    .font(Theme.display(48))
                    .foregroundStyle(Theme.amber)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text((lang == .fr ? "soit " : "that's ") +
                     Money.format(primary.monthly, currency: primary.currency, lang: lang) +
                     " " + Cadence.monthly.label(lang) +
                     " · \(primary.count) " + (lang == .fr ? "abonnements actifs" : "active subscriptions"))
                    .font(Theme.body(14))
                    .foregroundStyle(Theme.inkSoft)
            } else {
                Text(Money.format(0, currency: "CAD", lang: lang))
                    .font(Theme.display(48))
                    .foregroundStyle(Theme.amber)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.hairline, lineWidth: 1))
        )
    }

    // MARK: Per-currency breakdown (only when more than one currency)

    private var currencyBreakdown: some View {
        SectionCard(title: lang == .fr ? "Par devise" : "By currency") {
            VStack(spacing: 10) {
                ForEach(totals) { t in
                    HStack {
                        Text(t.currency)
                            .font(Theme.body(15, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(Money.format(t.annual, currency: t.currency, lang: lang) + (lang == .fr ? "/an" : "/yr"))
                                .font(Theme.body(15, weight: .semibold))
                                .foregroundStyle(Theme.amber)
                            Text(Money.format(t.monthly, currency: t.currency, lang: lang) + (lang == .fr ? "/mois" : "/mo"))
                                .font(Theme.body(12))
                                .foregroundStyle(Theme.inkSoft)
                        }
                    }
                    if t.id != totals.last?.id { Divider().background(Theme.hairline) }
                }
            }
        }
    }

    // MARK: Timeline — ce qui s'en vient

    private var timelineBlock: some View {
        SectionCard(title: lang == .fr ? "Ce qui s'en vient" : "Coming up") {
            VStack(spacing: 0) {
                ForEach(upcoming) { item in
                    NavigationLink {
                        SubscriptionDetailView(subscription: item.subscription)
                    } label: {
                        TimelineRow(item: item, lang: lang)
                    }
                    .buttonStyle(.plain)
                    if item.id != upcoming.last?.id { Divider().background(Theme.hairline) }
                }
            }
        }
    }

    // MARK: True-cost ranking

    private var rankingBlock: some View {
        SectionCard(title: lang == .fr ? "Le vrai coût, du plus cher au moins cher" : "True cost, priciest first") {
            VStack(spacing: 0) {
                ForEach(ranked.prefix(8).map { $0 }) { sub in
                    NavigationLink {
                        SubscriptionDetailView(subscription: sub)
                    } label: {
                        HStack {
                            Text(sub.name)
                                .font(Theme.body(15, weight: .medium))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(Money.format(sub.annualEquivalent, currency: sub.currency, lang: lang) + (lang == .fr ? "/an" : "/yr"))
                                    .font(Theme.body(14, weight: .semibold))
                                    .foregroundStyle(Theme.ink)
                                Text(sub.cadence.adjective(lang))
                                    .font(Theme.body(11))
                                    .foregroundStyle(Theme.inkSoft)
                            }
                        }
                        .padding(.vertical, 9)
                    }
                    .buttonStyle(.plain)
                    if sub.id != ranked.prefix(8).last?.id { Divider().background(Theme.hairline) }
                }
            }
        }
    }

    // MARK: Money saved

    @ViewBuilder private var savedBlock: some View {
        let savedCurrencies = currencies.filter { Dashboard.annualSaved(subs, currency: $0) > 0 }
        if !savedCurrencies.isEmpty {
            SectionCard(title: lang == .fr ? "Argent récupéré" : "Money clawed back") {
                VStack(spacing: 8) {
                    ForEach(savedCurrencies, id: \.self) { cur in
                        HStack {
                            Image(systemName: "scissors")
                                .foregroundStyle(Theme.sage)
                            Text(lang == .fr ? "Abonnements annulés" : "Cancelled subscriptions")
                                .font(Theme.body(14))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Text("+" + Money.format(Dashboard.annualSaved(subs, currency: cur), currency: cur, lang: lang) + (lang == .fr ? "/an" : "/yr"))
                                .font(Theme.body(15, weight: .semibold))
                                .foregroundStyle(Theme.sage)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Pieces

private struct TimelineRow: View {
    let item: UpcomingRenewal
    let lang: AppLang

    var body: some View {
        let days = item.days
        HStack(spacing: 12) {
            VStack(spacing: 1) {
                Text(item.date, format: .dateTime.day())
                    .font(Theme.display(20))
                    .foregroundStyle(Theme.urgencyColor(days: days))
                Text(item.date, format: .dateTime.month(.abbreviated))
                    .font(Theme.body(10, weight: .semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .textCase(.uppercase)
            }
            .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.subscription.name)
                    .font(Theme.body(15, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text(whenText(days: days))
                    .font(Theme.body(12))
                    .foregroundStyle(Theme.urgencyColor(days: days))
            }
            Spacer()
            Text(Money.format(item.subscription.amount, currency: item.subscription.currency, lang: lang))
                .font(Theme.body(14, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
        .padding(.vertical, 9)
    }

    private func whenText(days: Int) -> String {
        switch (days, lang) {
        case (..<0, .fr):  return "en retard"
        case (0, .fr):     return "aujourd'hui"
        case (1, .fr):     return "demain"
        case (_, .fr):     return "dans \(days) jours"
        case (..<0, .en):  return "overdue"
        case (0, .en):     return "today"
        case (1, .en):     return "tomorrow"
        case (_, .en):     return "in \(days) days"
        }
    }
}

private struct SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(Theme.body(13, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(Theme.inkSoft)
                .textCase(.uppercase)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.hairline, lineWidth: 1))
        )
    }
}

private struct EmptyDashboard: View {
    @Binding var showingAdd: Bool
    private let lang = AppLang.current
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 52))
                .foregroundStyle(Theme.amber)
            Text(lang == .fr ? "Ta carte d'abonnements est vide." : "Your subscription map is empty.")
                .font(Theme.display(22))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text(lang == .fr
                 ? "Ajoute un abonnement — ou scanne un reçu — et L'Abonné te préviendra la veille de chaque renouvellement."
                 : "Add a subscription — or scan a receipt — and L'Abonné will warn you the day before each renewal.")
                .font(Theme.body(15))
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            Button {
                showingAdd = true
            } label: {
                Label(lang == .fr ? "Ajouter un abonnement" : "Add a subscription", systemImage: "plus")
                    .font(Theme.body(16, weight: .semibold))
                    .padding(.horizontal, 20).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.amber)
        }
        .padding(.horizontal, 24)
    }
}
