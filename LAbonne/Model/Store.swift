import Foundation
import SwiftData

/// Builds the SwiftData container. Local-first: a plain on-disk store (no CloudKit) so the
/// subscription map — a sensitive picture of your spending — never leaves the device.
enum Store {
    static func makeContainer() -> ModelContainer {
        let schema = Schema([Subscription.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // A corrupt store shouldn't brick the app — fall back to in-memory so the user can
            // still work this session.
            Log.app.error("SwiftData container failed (\(error.localizedDescription, privacy: .public)); falling back to in-memory.")
            let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            // Force-unwrap is acceptable: an in-memory store has no disk to corrupt.
            return try! ModelContainer(for: schema, configurations: [mem])
        }
    }
}
