import Foundation
import UserNotifications

/// Schedules the signature renewal-eve pings: one local notification the day BEFORE each
/// renewal, so a silent annual auto-renew never sneaks past you. The whole set is rebuilt
/// idempotently from the current subscriptions on launch and after every edit, so rolled-
/// forward dates always carry the reminder with them.
@MainActor
enum RenewalNotifier {
    /// Stable identifier prefix so we can find and clear only our renewal-eve requests.
    private static let prefix = "renewal-eve-"

    /// Ask for permission gracefully. Returns the resulting authorization decision.
    @discardableResult
    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            Log.notif.error("Authorization request failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Current authorization status, for the Settings toggle and onboarding nudge.
    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Rebuild all renewal-eve notifications from scratch for the given subscriptions.
    /// Idempotent: clears our previous requests, then re-adds one per active, reminder-on sub
    /// whose eve is still in the future. No-ops cleanly when permission isn't granted.
    static func reschedule(for subs: [Subscription], lang: AppLang = .current) async {
        let center = UNUserNotificationCenter.current()

        let status = await authorizationStatus()
        // Always clear our old ones so a deleted/cancelled sub stops pinging.
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)

        guard status == .authorized || status == .provisional else { return }

        let now = Date()
        for sub in subs where !sub.isCancelled && sub.remindEve {
            guard let fireDate = sub.reminderDate, fireDate > now else { continue }

            let content = UNMutableNotificationContent()
            content.title = title(for: sub, lang: lang)
            content.body = body(for: sub, lang: lang)
            content.sound = .default
            content.threadIdentifier = "renewals"
            content.userInfo = ["subscriptionID": sub.id.uuidString]

            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(identifier: prefix + sub.id.uuidString,
                                                content: content, trigger: trigger)
            do {
                try await center.add(request)
            } catch {
                Log.notif.error("Failed to schedule eve for \(sub.name, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        Log.notif.info("Rescheduled renewal-eve notifications.")
    }

    // MARK: - Copy

    private static func title(for sub: Subscription, lang: AppLang) -> String {
        switch lang {
        case .fr: return "Demain : \(sub.name) se renouvelle"
        case .en: return "Tomorrow: \(sub.name) renews"
        }
    }

    private static func body(for sub: Subscription, lang: AppLang) -> String {
        let price = Money.format(sub.amount, currency: sub.currency, lang: lang)
        let cadence = sub.cadence.label(lang)
        switch lang {
        case .fr:
            let note = (sub.cancelNote?.isEmpty == false) ? " — annulation : \(sub.cancelNote!)" : ""
            return "\(price) \(cadence). Le moment d'annuler, c'est maintenant.\(note)"
        case .en:
            let note = (sub.cancelNote?.isEmpty == false) ? " — to cancel: \(sub.cancelNote!)" : ""
            return "\(price) \(cadence). If you're going to cancel, now's the time.\(note)"
        }
    }
}
