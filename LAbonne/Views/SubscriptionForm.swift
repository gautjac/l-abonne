import SwiftUI

/// The editable draft for a subscription, shared by the add and edit screens. Holding the
/// fields here (rather than in two near-identical Views) keeps validation and the receipt
/// pre-fill in one place.
struct SubscriptionDraft {
    var name: String = ""
    var amountText: String = ""
    var currency: String = "CAD"
    var cadence: Cadence = .monthly
    var nextRenewal: Date = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
    var category: String = ""
    var cancelNote: String = ""
    var cancelURL: String = ""
    var remindEve: Bool = true

    /// Parsed numeric amount (accepts comma or dot decimal).
    var amount: Double {
        ReceiptReading.parseAmount(amountText)
    }

    /// Ready to save? Needs a name and a positive amount.
    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && amount > 0
    }

    init() {}

    /// Build a draft from an existing subscription (edit path).
    init(from sub: Subscription) {
        name = sub.name
        amountText = sub.amount == sub.amount.rounded()
            ? String(format: "%.0f", sub.amount)
            : String(format: "%.2f", sub.amount)
        currency = sub.currency
        cadence = sub.cadence
        nextRenewal = sub.nextRenewal
        category = sub.category ?? ""
        cancelNote = sub.cancelNote ?? ""
        cancelURL = sub.cancelURLString ?? ""
        remindEve = sub.remindEve
    }

    /// Overlay whatever a receipt reading gave us, without clobbering fields the model left blank.
    mutating func apply(_ reading: ReceiptReading) {
        if !reading.service.isEmpty { name = reading.service }
        if reading.amount > 0 {
            amountText = reading.amount == reading.amount.rounded()
                ? String(format: "%.0f", reading.amount)
                : String(format: "%.2f", reading.amount)
        }
        let cur = reading.currency.uppercased()
        if !cur.isEmpty { currency = cur }
        if !reading.cadence.isEmpty { cadence = Cadence.parse(reading.cadence) }
        if let date = reading.renewalDate { nextRenewal = date }
        if !reading.category.isEmpty { category = reading.category }
    }

    /// Write the draft into a fresh Subscription.
    func makeSubscription() -> Subscription {
        Subscription(
            name: name.trimmingCharacters(in: .whitespaces),
            amount: amount,
            currency: currency,
            cadence: cadence,
            nextRenewal: nextRenewal,
            category: cleaned(category),
            cancelNote: cleaned(cancelNote),
            cancelURLString: cleaned(cancelURL),
            remindEve: remindEve
        )
    }

    /// Apply the draft onto an existing subscription (edit path).
    func write(into sub: Subscription) {
        sub.name = name.trimmingCharacters(in: .whitespaces)
        sub.amount = amount
        sub.currency = currency
        sub.cadence = cadence
        sub.nextRenewal = nextRenewal
        sub.category = cleaned(category)
        sub.cancelNote = cleaned(cancelNote)
        sub.cancelURLString = cleaned(cancelURL)
        sub.remindEve = remindEve
    }

    private func cleaned(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

/// The reusable field set. Bound to a draft; both add and edit render it.
struct SubscriptionFormFields: View {
    @Binding var draft: SubscriptionDraft
    private let lang = AppLang.current

    private let categorySuggestions = ["Streaming", "Musique", "Logiciels", "Nouvelles", "Infonuagique", "Jeux", "Santé"]

    var body: some View {
        Group {
            Section(lang == .fr ? "L'essentiel" : "Essentials") {
                TextField(lang == .fr ? "Nom (ex. Netflix)" : "Name (e.g. Netflix)", text: $draft.name)
                    .textInputAutocapitalization(.words)

                HStack {
                    TextField(lang == .fr ? "Montant" : "Amount", text: $draft.amountText)
                        .keyboardType(.decimalPad)
                    Picker("", selection: $draft.currency) {
                        ForEach(Money.common, id: \.self) { cur in
                            Text("\(cur)").tag(cur)
                        }
                    }
                    .labelsHidden()
                    .tint(Theme.amber)
                }

                Picker(lang == .fr ? "Cadence" : "Cadence", selection: $draft.cadence) {
                    ForEach(Cadence.allCases) { c in
                        Text(c.adjective(lang)).tag(c)
                    }
                }

                DatePicker(lang == .fr ? "Prochain renouvellement" : "Next renewal",
                           selection: $draft.nextRenewal, displayedComponents: .date)
            }

            Section(lang == .fr ? "Catégorie" : "Category") {
                TextField(lang == .fr ? "Catégorie (optionnel)" : "Category (optional)", text: $draft.category)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categorySuggestions, id: \.self) { s in
                            Button { draft.category = s } label: {
                                Text(s)
                                    .font(Theme.body(12, weight: .medium))
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(Capsule().fill(Theme.amber.opacity(0.12)))
                                    .foregroundStyle(Theme.rust)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Section(lang == .fr ? "Annuler, le moment venu" : "Cancelling, when the time comes") {
                TextField(lang == .fr ? "Comment annuler (note)" : "How to cancel (note)",
                          text: $draft.cancelNote, axis: .vertical)
                    .lineLimit(1...3)
                TextField(lang == .fr ? "Lien d'annulation" : "Cancellation link", text: $draft.cancelURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            Section {
                Toggle(lang == .fr ? "Me prévenir la veille" : "Warn me the day before", isOn: $draft.remindEve)
                    .tint(Theme.amber)
            } footer: {
                Text(lang == .fr
                     ? "L'Abonné t'enverra une notification la veille du renouvellement, à 9 h — quand il est encore temps d'annuler."
                     : "L'Abonné sends a notification the day before renewal, at 9 a.m. — while there's still time to cancel.")
            }
        }
    }
}
