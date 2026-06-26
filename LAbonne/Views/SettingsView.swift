import SwiftUI
import SwiftData
import UserNotifications

/// Réglages: the Claude API key (for receipt scanning) held in the Keychain, and the
/// notification permission status with a one-tap request. Plus the privacy note and an about
/// line — everything local, nothing tracked.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var allSubs: [Subscription]

    @State private var keyInput: String = ""
    @State private var keySaved: Bool = Keychain.hasAPIKey
    @State private var notifStatus: UNAuthorizationStatus = .notDetermined
    @State private var showingKey = false
    private let lang = AppLang.current

    var body: some View {
        NavigationStack {
            Form {
                notificationsSection
                apiKeySection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(lang == .fr ? "Réglages" : "Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(lang == .fr ? "OK" : "Done") { dismiss() }
                }
            }
            .task { await refreshNotifStatus() }
        }
    }

    // MARK: Notifications

    private var notificationsSection: some View {
        Section {
            HStack {
                Label(lang == .fr ? "Notifications" : "Notifications", systemImage: "bell.badge")
                Spacer()
                Text(statusLabel)
                    .font(Theme.body(13, weight: .medium))
                    .foregroundStyle(statusColor)
            }
            if notifStatus == .notDetermined {
                Button(lang == .fr ? "Autoriser les rappels" : "Allow reminders") {
                    Task {
                        _ = await RenewalNotifier.requestAuthorization()
                        await refreshNotifStatus()
                        await RenewalNotifier.reschedule(for: allSubs)
                    }
                }
                .tint(Theme.amber)
            } else if notifStatus == .denied {
                Button(lang == .fr ? "Ouvrir les Réglages système" : "Open system Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .tint(Theme.rust)
            }
        } header: {
            Text(lang == .fr ? "Le rappel de la veille" : "The day-before reminder")
        } footer: {
            Text(lang == .fr
                 ? "Le cœur de L'Abonné : une notification la veille de chaque renouvellement, à 9 h, pendant qu'il est encore temps d'annuler."
                 : "The heart of L'Abonné: a notification the day before each renewal, at 9 a.m., while there's still time to cancel.")
        }
    }

    // MARK: API key

    private var apiKeySection: some View {
        Section {
            if keySaved {
                HStack {
                    Label(lang == .fr ? "Clé enregistrée" : "Key saved", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Theme.sage)
                    Spacer()
                    Button(lang == .fr ? "Retirer" : "Remove", role: .destructive) {
                        Keychain.deleteAPIKey()
                        keySaved = false
                        keyInput = ""
                    }
                }
            } else {
                HStack {
                    if showingKey {
                        TextField("sk-ant-…", text: $keyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("sk-ant-…", text: $keyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    Button { showingKey.toggle() } label: {
                        Image(systemName: showingKey ? "eye.slash" : "eye")
                    }
                    .tint(Theme.inkSoft)
                }
                Button(lang == .fr ? "Enregistrer la clé" : "Save key") {
                    if Keychain.setAPIKey(keyInput) {
                        keySaved = Keychain.hasAPIKey
                        keyInput = ""
                    }
                }
                .disabled(keyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                .tint(Theme.amber)
            }
        } header: {
            Text(lang == .fr ? "Clé Claude (lecture des reçus)" : "Claude key (receipt scanning)")
        } footer: {
            Text(lang == .fr
                 ? "Optionnel. Stockée dans le trousseau de l'appareil, jamais transmise ailleurs qu'à Anthropic au moment d'un scan. Sans clé, la saisie manuelle fonctionne entièrement."
                 : "Optional. Stored in the device Keychain, never sent anywhere but Anthropic at scan time. Without a key, manual entry works fully.")
        }
    }

    // MARK: About

    private var aboutSection: some View {
        Section {
            HStack {
                Text(lang == .fr ? "Tes données" : "Your data")
                Spacer()
                Text(lang == .fr ? "100 % local" : "100% local")
                    .foregroundStyle(Theme.sage)
                    .font(Theme.body(13, weight: .medium))
            }
            HStack {
                Text("Version")
                Spacer()
                Text("1.0.0").foregroundStyle(Theme.inkSoft)
            }
        } footer: {
            Text(lang == .fr
                 ? "L'Abonné — tue les renouvellements automatiques silencieux. Aucun compte, aucun nuage, aucune publicité."
                 : "L'Abonné — kills silent auto-renewals. No account, no cloud, no ads.")
        }
    }

    // MARK: Helpers

    private func refreshNotifStatus() async {
        notifStatus = await RenewalNotifier.authorizationStatus()
    }

    private var statusLabel: String {
        switch (notifStatus, lang) {
        case (.authorized, .fr), (.provisional, .fr): return "activées"
        case (.denied, .fr):       return "refusées"
        case (_, .fr):             return "à autoriser"
        case (.authorized, .en), (.provisional, .en): return "on"
        case (.denied, .en):       return "off"
        case (_, .en):             return "ask"
        }
    }

    private var statusColor: Color {
        switch notifStatus {
        case .authorized, .provisional: return Theme.sage
        case .denied: return Theme.rust
        default: return Theme.gold
        }
    }
}
