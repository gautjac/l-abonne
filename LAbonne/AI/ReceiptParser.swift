import Foundation

/// The structured reading of a receipt / subscription-confirmation screenshot, returned by
/// Claude via a forced tool call so the shape is always valid. Every field is optional-ish:
/// the model fills what it can see and leaves the rest blank, then the user confirms.
struct ReceiptReading: Codable, Equatable {
    /// The service / merchant name, e.g. "Netflix", "Adobe Creative Cloud", "Spotify".
    var service: String
    /// The amount charged, as a number. 0 when the receipt didn't show one.
    var amount: Double
    /// ISO 4217 currency code the model inferred, e.g. "CAD", "USD", "EUR". May be empty.
    var currency: String
    /// One of "monthly" | "quarterly" | "yearly" — the billing cadence. May be empty.
    var cadence: String
    /// The next renewal / next-charge date in ISO 8601 (yyyy-MM-dd). May be empty.
    var nextRenewal: String
    /// A short category guess, e.g. "Streaming", "Logiciels". May be empty.
    var category: String

    enum CodingKeys: String, CodingKey {
        case service, amount, currency, cadence, nextRenewal, category
    }

    // Tolerant decoding: the model may send amount as a string, or omit fields entirely.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        service = (try? c.decode(String.self, forKey: .service)) ?? ""
        if let d = try? c.decode(Double.self, forKey: .amount) {
            amount = d
        } else if let s = try? c.decode(String.self, forKey: .amount) {
            amount = ReceiptReading.parseAmount(s)
        } else {
            amount = 0
        }
        currency = (try? c.decode(String.self, forKey: .currency)) ?? ""
        cadence = (try? c.decode(String.self, forKey: .cadence)) ?? ""
        nextRenewal = (try? c.decode(String.self, forKey: .nextRenewal)) ?? ""
        category = (try? c.decode(String.self, forKey: .category)) ?? ""
    }

    init(service: String, amount: Double, currency: String, cadence: String, nextRenewal: String, category: String) {
        self.service = service
        self.amount = amount
        self.currency = currency
        self.cadence = cadence
        self.nextRenewal = nextRenewal
        self.category = category
    }

    /// Pull a number out of a messy money string like "16,99 $" or "$1,299.00".
    static func parseAmount(_ raw: String) -> Double {
        var s = raw.filter { $0.isNumber || $0 == "." || $0 == "," }
        // If both separators present, assume the last one is the decimal.
        if s.contains(","), s.contains(".") {
            if let lastComma = s.lastIndex(of: ","), let lastDot = s.lastIndex(of: ".") {
                if lastComma > lastDot { s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
                else { s = s.replacingOccurrences(of: ",", with: "") }
            }
        } else if s.contains(",") {
            // Comma as decimal (FR) when it looks like a decimal, else thousands.
            let parts = s.split(separator: ",")
            if let last = parts.last, last.count == 2, parts.count == 2 {
                s = s.replacingOccurrences(of: ",", with: ".")
            } else {
                s = s.replacingOccurrences(of: ",", with: "")
            }
        }
        return Double(s) ?? 0
    }

    /// Parse the ISO date string into a `Date`, or nil if blank/unparseable.
    var renewalDate: Date? {
        let trimmed = nextRenewal.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        for fmt in ["yyyy-MM-dd", "yyyy/MM/dd", "MM/dd/yyyy", "dd/MM/yyyy", "yyyy-MM-dd'T'HH:mm:ssZ"] {
            f.dateFormat = fmt
            if let d = f.date(from: trimmed) { return d }
        }
        return nil
    }
}

// MARK: - Errors

enum ParseError: LocalizedError {
    case missingKey
    case badImage
    case http(status: Int, message: String)
    case noToolUse
    case decoding(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "Aucune clé API. Ajoute-la dans les Réglages pour lire un reçu automatiquement — ou saisis la fiche à la main."
        case .badImage:
            return "Cette image n'a pas pu être préparée — réessaie avec une autre."
        case .http(let status, let message):
            return "Erreur \(status) : \(message)"
        case .noToolUse:
            return "Lecture impossible du reçu. Saisis les détails à la main."
        case .decoding(let detail):
            return "Lecture du reçu impossible : \(detail)"
        case .transport(let detail):
            return "Réseau : \(detail)"
        }
    }
}

// MARK: - Client

/// Calls Anthropic's Messages API directly over HTTPS (Swift has no official SDK), sending a
/// base64 JPEG of the receipt / confirmation screenshot. A forced `tool_use` makes
/// `claude-opus-4-8` return STRICT structured JSON — {service, amount, currency, cadence,
/// nextRenewal, category} — instead of prose, which then pre-fills the add form.
///
/// `Sendable` + `async` so the UI awaits the reading without blocking.
struct ReceiptParser: Sendable {
    private let model = "claude-opus-4-8"
    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private let anthropicVersion = "2023-06-01"

    /// Read a receipt JPEG into structured subscription fields.
    /// - Parameter jpeg: a JPEG-encoded image (the app downsizes before calling).
    func read(jpeg: Data, lang: AppLang = .current) async throws -> ReceiptReading {
        guard !jpeg.isEmpty else { throw ParseError.badImage }
        guard let key = Keychain.apiKey(), !key.isEmpty else { throw ParseError.missingKey }

        let base64 = jpeg.base64EncodedString()

        let schema: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "properties": [
                "service": [
                    "type": "string",
                    "description": "The subscription service or merchant name exactly as shown, e.g. 'Netflix', 'Adobe Creative Cloud', 'Spotify Premium', 'iCloud+'. Empty string if not legible.",
                ],
                "amount": [
                    "type": "number",
                    "description": "The recurring charge amount as a plain number (e.g. 16.99). Use the recurring/subscription price, not a one-time fee or tax line. 0 if not legible.",
                ],
                "currency": [
                    "type": "string",
                    "description": "ISO 4217 currency code inferred from the symbol or text, e.g. 'CAD', 'USD', 'EUR', 'GBP'. Prefer 'CAD' for a bare '$' on a Canadian-looking receipt, otherwise 'USD'. Empty string if unknown.",
                ],
                "cadence": [
                    "type": "string",
                    "enum": ["monthly", "quarterly", "yearly", ""],
                    "description": "Billing cadence: 'monthly', 'quarterly', or 'yearly'. Map 'par mois'/'/mo' to monthly, 'par année'/'annual'/'/yr' to yearly. Empty string if not stated.",
                ],
                "nextRenewal": [
                    "type": "string",
                    "description": "The next renewal / next-charge / 'prochaine facturation' date in ISO format yyyy-MM-dd. If the receipt shows only the charge date and a yearly cadence, you may give that date one period later. Empty string if no date is shown.",
                ],
                "category": [
                    "type": "string",
                    "description": "A short one-word-ish category in the receipt's language, e.g. 'Streaming', 'Logiciels', 'Nouvelles', 'Musique', 'Infonuagique'. Empty string if unclear.",
                ],
            ],
            "required": ["service", "amount", "currency", "cadence", "nextRenewal", "category"],
        ]

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "system": systemPrompt(lang),
            "tools": [[
                "name": "record_subscription",
                "description": "Record the subscription details read from the receipt or confirmation screenshot.",
                "input_schema": schema,
            ]],
            // Force the answer THROUGH the tool — guarantees validated structured output.
            "tool_choice": ["type": "tool", "name": "record_subscription"],
            "messages": [[
                "role": "user",
                "content": [
                    [
                        "type": "image",
                        "source": [
                            "type": "base64",
                            "media_type": "image/jpeg",
                            "data": base64,
                        ],
                    ],
                    [
                        "type": "text",
                        "text": "Voici un reçu ou une capture d'écran de confirmation d'abonnement. Lis-en le service, le montant récurrent, la devise, la cadence de facturation, la prochaine date de renouvellement et une catégorie. Renvoie uniquement l'appel d'outil structuré.",
                    ],
                ],
            ]],
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue(anthropicVersion, forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 90

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ParseError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw ParseError.transport("réponse non-HTTP")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ParseError.http(status: http.statusCode, message: Self.errorMessage(from: data))
        }

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = root["content"] as? [[String: Any]] else {
            throw ParseError.noToolUse
        }
        guard let toolUse = content.first(where: { ($0["type"] as? String) == "tool_use" }),
              let input = toolUse["input"] as? [String: Any] else {
            throw ParseError.noToolUse
        }
        do {
            let inputData = try JSONSerialization.data(withJSONObject: input)
            return try JSONDecoder().decode(ReceiptReading.self, from: inputData)
        } catch {
            throw ParseError.decoding(error.localizedDescription)
        }
    }

    // MARK: System prompt

    private func systemPrompt(_ lang: AppLang) -> String {
        let language = lang == .fr
            ? "Le contexte est québécois : un '$' nu désigne généralement le dollar canadien (CAD)."
            : "Default a bare '$' to USD unless the receipt clearly looks Canadian, then CAD."
        return """
        You read receipts and subscription-confirmation screenshots for L'Abonné, an app that \
        maps a person's recurring charges and warns them the day before each renewal. Your job \
        is to extract the recurring subscription's details accurately. \(language)

        Rules:
        - Report the RECURRING subscription price, not one-time charges, setup fees, prorated \
        amounts, or tax lines. If the receipt shows several prices, choose the ongoing \
        subscription amount.
        - Infer the cadence from words like 'monthly', 'mensuel', 'par mois', '/mo', 'annual', \
        'annuel', 'par année', '/yr', 'quarterly', 'trimestriel'. Use exactly one of \
        'monthly', 'quarterly', 'yearly', or empty.
        - For nextRenewal, prefer an explicit 'next charge', 'renews on', 'prochaine \
        facturation', or 'expires' date, formatted yyyy-MM-dd. If only a charge date and a \
        cadence are shown, you may compute the next renewal one full period later.
        - Currency is an ISO 4217 code (CAD, USD, EUR, GBP, …).
        - Leave any field you cannot read confidently as an empty string (or 0 for amount). \
        Never guess a service name or a number that isn't on the image.
        - Return ONLY the structured tool call. No prose.
        """
    }

    private static func errorMessage(from data: Data) -> String {
        if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = root["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        return String(data: data, encoding: .utf8) ?? "erreur inconnue"
    }
}
