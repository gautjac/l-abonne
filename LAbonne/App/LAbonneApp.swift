import SwiftUI
import SwiftData

/// L'Abonné — the subscriber. Kills silent annual auto-renewals by mapping every recurring
/// charge and pinging you the day BEFORE each renewal, while it's still cancellable.
@main
struct LAbonneApp: App {
    /// One shared local SwiftData container for the whole app.
    let container: ModelContainer = Store.makeContainer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
                .tint(Theme.amber)
                .task {
                    // On launch: roll any past renewals forward, then rebuild the eve pings so
                    // a date that quietly rolled keeps its reminder.
                    await Launch.refresh(container: container)
                }
        }
    }
}

/// Launch-time housekeeping, kept off the views.
@MainActor
enum Launch {
    /// Roll past-due renewals forward and reschedule every renewal-eve notification.
    static func refresh(container: ModelContainer) async {
        let context = container.mainContext
        let descriptor = FetchDescriptor<Subscription>()
        guard let subs = try? context.fetch(descriptor) else { return }

        var changed = false
        for sub in subs where sub.rollForwardIfPast() { changed = true }
        if changed { try? context.save() }

        await RenewalNotifier.reschedule(for: subs)
    }
}
