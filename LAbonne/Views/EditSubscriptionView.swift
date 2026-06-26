import SwiftUI
import SwiftData

/// Edit an existing subscription. Reuses the shared form fields; on save it writes back and
/// reschedules the renewal-eve ping for the (possibly new) date.
struct EditSubscriptionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allSubs: [Subscription]

    let subscription: Subscription
    @State private var draft: SubscriptionDraft
    private let lang = AppLang.current

    init(subscription: Subscription) {
        self.subscription = subscription
        _draft = State(initialValue: SubscriptionDraft(from: subscription))
    }

    var body: some View {
        NavigationStack {
            Form {
                SubscriptionFormFields(draft: $draft)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(lang == .fr ? "Modifier" : "Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(lang == .fr ? "Annuler" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(lang == .fr ? "Enregistrer" : "Save") { save() }
                        .disabled(!draft.isValid)
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func save() {
        draft.write(into: subscription)
        try? context.save()
        Task { await RenewalNotifier.reschedule(for: allSubs) }
        dismiss()
    }
}
