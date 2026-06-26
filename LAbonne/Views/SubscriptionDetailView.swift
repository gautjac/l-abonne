import SwiftUI
import SwiftData

/// One subscription, in full: the real numbers (monthly-equivalent + annual), when it renews,
/// the cancel note + link, and the verbs — edit, mark cancelled / reactivate, delete.
struct SubscriptionDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allSubs: [Subscription]

    @Bindable var subscription: Subscription
    @State private var showingEdit = false
    @State private var showingDeleteConfirm = false
    private let lang = AppLang.current

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                numbersCard
                renewalCard
                if subscription.cancelNote != nil || subscription.cancelURL != nil {
                    cancelCard
                }
                actionButtons
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .background(Theme.paper.ignoresSafeArea())
        .navigationTitle(subscription.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(lang == .fr ? "Modifier" : "Edit") { showingEdit = true }
            }
        }
        .sheet(isPresented: $showingEdit) {
            EditSubscriptionView(subscription: subscription)
        }
        .alert(lang == .fr ? "Supprimer cet abonnement ?" : "Delete this subscription?",
               isPresented: $showingDeleteConfirm) {
            Button(lang == .fr ? "Supprimer" : "Delete", role: .destructive) { performDelete() }
            Button(lang == .fr ? "Annuler" : "Cancel", role: .cancel) {}
        } message: {
            Text(lang == .fr ? "Cette action est définitive." : "This can't be undone.")
        }
    }

    // MARK: Pieces

    private var header: some View {
        VStack(spacing: 8) {
            CategoryGlyph(category: subscription.category)
                .scaleEffect(1.4)
                .frame(height: 54)
            if let cat = subscription.category, !cat.isEmpty {
                Text(cat)
                    .font(Theme.body(13, weight: .medium))
                    .foregroundStyle(Theme.rust)
            }
            if subscription.isCancelled {
                Label(lang == .fr ? "Annulé" : "Cancelled", systemImage: "xmark.circle.fill")
                    .font(Theme.body(13, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(.top, 8)
    }

    private var numbersCard: some View {
        DetailCard {
            HStack(spacing: 0) {
                numberCell(
                    Money.format(subscription.amount, currency: subscription.currency, lang: lang),
                    subscription.cadence.label(lang)
                )
                Divider().frame(height: 44).background(Theme.hairline)
                numberCell(
                    Money.format(subscription.monthlyEquivalent, currency: subscription.currency, lang: lang),
                    lang == .fr ? "équiv. par mois" : "monthly equiv."
                )
                Divider().frame(height: 44).background(Theme.hairline)
                numberCell(
                    Money.format(subscription.annualEquivalent, currency: subscription.currency, lang: lang),
                    lang == .fr ? "par année" : "per year",
                    highlight: true
                )
            }
        }
    }

    private func numberCell(_ value: String, _ caption: String, highlight: Bool = false) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(Theme.display(highlight ? 19 : 17))
                .foregroundStyle(highlight ? Theme.amber : Theme.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(caption)
                .font(Theme.body(10))
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private var renewalCard: some View {
        DetailCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang == .fr ? "Prochain renouvellement" : "Next renewal")
                        .font(Theme.body(12, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .textCase(.uppercase)
                    Text(subscription.nextRenewal, format: .dateTime.weekday(.wide).day().month(.wide).year())
                        .font(Theme.body(16, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    if !subscription.isCancelled {
                        Text(renewalCountdown)
                            .font(Theme.body(13, weight: .medium))
                            .foregroundStyle(Theme.urgencyColor(days: subscription.daysUntilRenewal))
                    }
                }
                Spacer()
                Image(systemName: subscription.remindEve && !subscription.isCancelled ? "bell.fill" : "bell.slash")
                    .font(.system(size: 20))
                    .foregroundStyle(subscription.remindEve && !subscription.isCancelled ? Theme.amber : Theme.inkSoft)
            }
        }
    }

    private var cancelCard: some View {
        DetailCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(lang == .fr ? "Pour annuler" : "To cancel")
                    .font(Theme.body(12, weight: .semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .textCase(.uppercase)
                if let note = subscription.cancelNote, !note.isEmpty {
                    Text(note)
                        .font(Theme.body(14))
                        .foregroundStyle(Theme.ink)
                }
                if let url = subscription.cancelURL {
                    Link(destination: url) {
                        Label(lang == .fr ? "Ouvrir la page d'annulation" : "Open cancellation page",
                              systemImage: "arrow.up.right.square")
                            .font(Theme.body(14, weight: .medium))
                            .foregroundStyle(Theme.rust)
                    }
                }
            }
        }
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            if subscription.isCancelled {
                Button {
                    reactivate()
                } label: {
                    Label(lang == .fr ? "Réactiver" : "Reactivate", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.sage)
            } else {
                Button {
                    markCancelled()
                } label: {
                    Label(lang == .fr ? "Marquer comme annulé" : "Mark as cancelled", systemImage: "scissors")
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.amber)
            }

            Button(role: .destructive) {
                showingDeleteConfirm = true
            } label: {
                Label(lang == .fr ? "Supprimer" : "Delete", systemImage: "trash")
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
            }
            .buttonStyle(.bordered)
            .tint(.red)
        }
        .padding(.top, 4)
    }

    private var renewalCountdown: String {
        let d = subscription.daysUntilRenewal
        switch (d, lang) {
        case (..<0, .fr): return "en retard de \(-d) jour\(d == -1 ? "" : "s")"
        case (0, .fr):    return "aujourd'hui"
        case (1, .fr):    return "demain — dernière chance d'annuler"
        case (_, .fr):    return "dans \(d) jours"
        case (..<0, .en): return "overdue by \(-d) day\(d == -1 ? "" : "s")"
        case (0, .en):    return "today"
        case (1, .en):    return "tomorrow — last chance to cancel"
        case (_, .en):    return "in \(d) days"
        }
    }

    // MARK: Mutations

    private func markCancelled() {
        subscription.isCancelled = true
        subscription.cancelledAt = Date()
        try? context.save()
        Task { await RenewalNotifier.reschedule(for: allSubs) }
    }

    private func reactivate() {
        subscription.isCancelled = false
        subscription.cancelledAt = nil
        subscription.rollForwardIfPast()
        try? context.save()
        Task { await RenewalNotifier.reschedule(for: allSubs) }
    }

    private func performDelete() {
        context.delete(subscription)
        try? context.save()
        Task { await RenewalNotifier.reschedule(for: allSubs.filter { $0.id != subscription.id }) }
        dismiss()
    }
}

// MARK: - Card chrome

struct DetailCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Theme.card)
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.hairline, lineWidth: 1))
            )
    }
}
