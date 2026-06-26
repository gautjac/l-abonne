import SwiftUI
import SwiftData

/// Add a subscription — fast by hand, or in one shot from a receipt / confirmation screenshot
/// (the signature). Scanning needs a Claude key in Settings; without one, the manual form is
/// fully functional.
struct AddSubscriptionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query private var allSubs: [Subscription]
    @State private var draft = SubscriptionDraft()

    @State private var showingPhotoPicker = false
    @State private var showingCamera = false
    @State private var scanState: ScanState = .idle
    @State private var scanError: String?

    private let lang = AppLang.current

    enum ScanState: Equatable { case idle, scanning, done }

    var body: some View {
        NavigationStack {
            Form {
                scanSection
                SubscriptionFormFields(draft: $draft)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(lang == .fr ? "Nouvel abonnement" : "New subscription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(lang == .fr ? "Annuler" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(lang == .fr ? "Ajouter" : "Add") { save() }
                        .disabled(!draft.isValid)
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showingPhotoPicker) {
                PhotoPicker { image in handle(image) }
            }
            .fullScreenCover(isPresented: $showingCamera) {
                CameraPicker { image in handle(image) }
                    .ignoresSafeArea()
            }
            .alert(lang == .fr ? "Lecture du reçu" : "Receipt scan",
                   isPresented: Binding(get: { scanError != nil }, set: { if !$0 { scanError = nil } })) {
                Button("OK", role: .cancel) { scanError = nil }
            } message: {
                Text(scanError ?? "")
            }
        }
    }

    // MARK: Scan (signature)

    private var scanSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.viewfinder")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.amber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .fr ? "Scanner un reçu" : "Scan a receipt")
                            .font(Theme.body(16, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                        Text(lang == .fr
                             ? "Photographie un reçu ou choisis une capture — l'IA pré-remplit la fiche."
                             : "Photograph a receipt or pick a screenshot — AI pre-fills the form.")
                            .font(Theme.body(12))
                            .foregroundStyle(Theme.inkSoft)
                    }
                }

                if scanState == .scanning {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(lang == .fr ? "Lecture en cours…" : "Reading…")
                            .font(Theme.body(13))
                            .foregroundStyle(Theme.inkSoft)
                    }
                } else {
                    HStack(spacing: 10) {
                        Button {
                            showingCamera = true
                        } label: {
                            Label(lang == .fr ? "Appareil photo" : "Camera", systemImage: "camera.fill")
                                .font(Theme.body(14, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.amber)
                        .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))

                        Button {
                            showingPhotoPicker = true
                        } label: {
                            Label(lang == .fr ? "Galerie" : "Library", systemImage: "photo.on.rectangle")
                                .font(Theme.body(14, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.rust)
                    }
                }

                if scanState == .done {
                    Label(lang == .fr ? "Fiche pré-remplie — vérifie et ajuste." : "Form pre-filled — review and tweak.",
                          systemImage: "checkmark.seal.fill")
                        .font(Theme.body(12, weight: .medium))
                        .foregroundStyle(Theme.sage)
                }

                if !Keychain.hasAPIKey {
                    Text(lang == .fr
                         ? "Astuce : ajoute ta clé Claude dans les Réglages pour activer la lecture automatique. La saisie manuelle fonctionne sans clé."
                         : "Tip: add your Claude key in Settings to enable auto-reading. Manual entry works without a key.")
                        .font(Theme.body(11))
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .padding(.vertical, 4)
            .listRowBackground(Theme.card)
        }
    }

    // MARK: Actions

    private func handle(_ image: UIImage) {
        guard let jpeg = ImageWork.prepared(image) else {
            scanError = ParseError.badImage.errorDescription
            return
        }
        scanState = .scanning
        Task {
            do {
                let reading = try await ReceiptParser().read(jpeg: jpeg, lang: lang)
                await MainActor.run {
                    draft.apply(reading)
                    scanState = .done
                }
            } catch {
                await MainActor.run {
                    scanState = .idle
                    scanError = (error as? ParseError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }

    private func save() {
        let sub = draft.makeSubscription()
        context.insert(sub)
        try? context.save()
        Task { await RenewalNotifier.reschedule(for: allSubs + [sub]) }
        dismiss()
    }
}
