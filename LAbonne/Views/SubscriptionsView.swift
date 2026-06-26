import SwiftUI
import SwiftData

/// The full ledger: every subscription, filterable by category, with active ones up top and a
/// collapsed "Annulés" section keeping the history of what you've cut. Swipe to delete.
struct SubscriptionsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Subscription.nextRenewal, order: .forward) private var subs: [Subscription]
    @Binding var showingAdd: Bool

    @State private var showingSettings = false
    @State private var selectedCategory: String? = nil
    private let lang = AppLang.current

    private var categories: [String] { Dashboard.categories(subs) }

    private var activeFiltered: [Subscription] {
        Dashboard.byTrueCost(subs).filter { sub in
            guard let cat = selectedCategory else { return true }
            return (sub.category ?? "") == cat
        }
    }

    private var cancelled: [Subscription] {
        subs.filter { $0.isCancelled }.sorted { ($0.cancelledAt ?? .distantPast) > ($1.cancelledAt ?? .distantPast) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if subs.isEmpty {
                    emptyState
                } else {
                    List {
                        if !categories.isEmpty {
                            Section {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        FilterChip(label: lang == .fr ? "Tout" : "All",
                                                   selected: selectedCategory == nil) {
                                            selectedCategory = nil
                                        }
                                        ForEach(categories, id: \.self) { cat in
                                            FilterChip(label: cat, selected: selectedCategory == cat) {
                                                selectedCategory = (selectedCategory == cat) ? nil : cat
                                            }
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                            }
                            .listRowBackground(Theme.paper)
                        }

                        Section(lang == .fr ? "Actifs" : "Active") {
                            ForEach(activeFiltered) { sub in
                                NavigationLink {
                                    SubscriptionDetailView(subscription: sub)
                                } label: {
                                    SubscriptionRow(sub: sub, lang: lang)
                                }
                                .listRowBackground(Theme.card)
                            }
                            .onDelete { offsets in delete(activeFiltered, at: offsets) }
                        }

                        if !cancelled.isEmpty {
                            Section(lang == .fr ? "Annulés" : "Cancelled") {
                                ForEach(cancelled) { sub in
                                    NavigationLink {
                                        SubscriptionDetailView(subscription: sub)
                                    } label: {
                                        SubscriptionRow(sub: sub, lang: lang)
                                            .opacity(0.6)
                                    }
                                    .listRowBackground(Theme.card)
                                }
                                .onDelete { offsets in delete(cancelled, at: offsets) }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Theme.paper)
                }
            }
            .background(Theme.paper.ignoresSafeArea())
            .navigationTitle(lang == .fr ? "Abonnements" : "Subscriptions")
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

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.system(size: 46))
                .foregroundStyle(Theme.amber)
            Text(lang == .fr ? "Aucun abonnement encore." : "No subscriptions yet.")
                .font(Theme.display(20))
                .foregroundStyle(Theme.ink)
            Button {
                showingAdd = true
            } label: {
                Label(lang == .fr ? "Ajouter" : "Add", systemImage: "plus")
                    .padding(.horizontal, 18).padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.amber)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
    }

    private func delete(_ list: [Subscription], at offsets: IndexSet) {
        for index in offsets {
            context.delete(list[index])
        }
        try? context.save()
        Task { await RenewalNotifier.reschedule(for: subs) }
    }
}

// MARK: - Row

struct SubscriptionRow: View {
    let sub: Subscription
    let lang: AppLang

    var body: some View {
        HStack(spacing: 12) {
            CategoryGlyph(category: sub.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(sub.name)
                    .font(Theme.body(16, weight: .medium))
                    .foregroundStyle(Theme.ink)
                HStack(spacing: 6) {
                    Text(Money.format(sub.amount, currency: sub.currency, lang: lang))
                    Text("·")
                    Text(sub.cadence.adjective(lang).lowercased())
                    if !sub.isCancelled {
                        Text("·")
                        Text(renewalHint)
                            .foregroundStyle(Theme.urgencyColor(days: sub.daysUntilRenewal))
                    }
                }
                .font(Theme.body(12))
                .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(Money.formatCompact(sub.annualEquivalent, currency: sub.currency, lang: lang))
                    .font(Theme.body(14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(lang == .fr ? "/an" : "/yr")
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(.vertical, 4)
    }

    private var renewalHint: String {
        let d = sub.daysUntilRenewal
        switch (d, lang) {
        case (..<0, .fr): return "en retard"
        case (0, .fr):    return "aujourd'hui"
        case (1, .fr):    return "demain"
        case (_, .fr):    return "dans \(d) j"
        case (..<0, .en): return "overdue"
        case (0, .en):    return "today"
        case (1, .en):    return "tomorrow"
        case (_, .en):    return "in \(d)d"
        }
    }
}

struct CategoryGlyph: View {
    let category: String?
    var body: some View {
        ZStack {
            Circle().fill(Theme.amber.opacity(0.12))
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.amber)
        }
        .frame(width: 38, height: 38)
    }

    private var symbol: String {
        let c = (category ?? "").lowercased()
        if c.contains("stream") || c.contains("vidéo") || c.contains("video") { return "play.tv" }
        if c.contains("music") || c.contains("musi") { return "music.note" }
        if c.contains("news") || c.contains("nouvel") || c.contains("journal") { return "newspaper" }
        if c.contains("logiciel") || c.contains("software") || c.contains("app") { return "app.badge" }
        if c.contains("cloud") || c.contains("nuag") || c.contains("stockage") { return "cloud" }
        if c.contains("game") || c.contains("jeu") { return "gamecontroller" }
        if c.contains("santé") || c.contains("health") || c.contains("fit") { return "heart" }
        return "creditcard"
    }
}

private struct FilterChip: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label)
                .font(Theme.body(13, weight: .medium))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(
                    Capsule().fill(selected ? Theme.amber : Theme.card)
                )
                .foregroundStyle(selected ? .white : Theme.ink)
                .overlay(Capsule().stroke(Theme.hairline, lineWidth: selected ? 0 : 1))
        }
        .buttonStyle(.plain)
    }
}
