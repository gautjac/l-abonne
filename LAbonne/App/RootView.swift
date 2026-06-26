import SwiftUI
import SwiftData

/// The two-tab spine: the money map (Tableau) and the list of subscriptions (Abonnements).
/// Settings lives behind a gear in each, so the API key + notification toggle are always near.
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Subscription.nextRenewal, order: .forward) private var subscriptions: [Subscription]

    @State private var showingAdd = false

    var body: some View {
        TabView {
            DashboardView(showingAdd: $showingAdd)
                .tabItem { Label("Tableau", systemImage: "chart.pie.fill") }

            SubscriptionsView(showingAdd: $showingAdd)
                .tabItem { Label("Abonnements", systemImage: "list.bullet.rectangle.portrait.fill") }
        }
        .tint(Theme.amber)
        .sheet(isPresented: $showingAdd) {
            AddSubscriptionView()
        }
        .onChange(of: subscriptions.map(\.id)) {
            // Keep the eve pings in lockstep with the live set after any add/delete.
            Task { await RenewalNotifier.reschedule(for: subscriptions) }
        }
    }
}
