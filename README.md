# L'Abonné

**The subscriber.** A native iOS app that kills silent annual auto-renewals.

The signature mechanic: L'Abonné builds your true subscription map and pings you the **day before** each renewal — especially the expensive annual ones — *not* after the charge, when it's too late.

> « Demain : Netflix se renouvelle — 16,99 $/mois. Le moment d'annuler, c'est maintenant. »

## What it does

- **Add fast.** Name, amount, currency (default CAD), cadence (monthly / quarterly / yearly), next renewal date, optional category, optional cancel note + cancellation link.
- **Scan a receipt (signature).** Photograph a receipt or pick a confirmation screenshot; with your own Claude API key (stored in the device Keychain), L'Abonné uses Claude **vision** to read `{service, amount, currency, cadence, next renewal}` and pre-fills the form. No key? Manual entry works fully.
- **The money map.** True monthly-equivalent and annual totals (every cadence normalized so a $199/yr plan is compared honestly against a $16.99/mo one), a "ce qui s'en vient" timeline of upcoming renewals, a true-cost ranking, and the big number: **what you spend per year on subscriptions.** Multi-currency, never faking an exchange rate.
- **Renewal-eve notifications.** One local notification the day before each renewal, at 9 a.m. The whole set is rebuilt idempotently on launch and after every edit, so a date that rolls forward keeps its reminder.
- **Edit, delete, mark cancelled.** Cancellations leave the ledger but feed an "argent récupéré" tally of money clawed back.

Everything is **local and private** — SwiftData on device, no account, no cloud, no ads. French-first UI, warm ledger palette (burnt amber + ink on paper cream) with a serif for the money numbers.

## Build

```bash
cd ~/Claude/apps/l-abonne
xcodegen generate
xcodebuild -project LAbonne.xcodeproj -scheme LAbonne \
  -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

Run the tests (cadence math, roll-forward, receipt parsing) with `… -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test`.

## Notes

- **Receipt scanning needs your own Anthropic API key**, pasted in Réglages → *Clé Claude*. It's kept in the Keychain and only ever sent to Anthropic at scan time. The app is fully usable without it.
- Module/target/scheme is `LAbonne` (ASCII); the display name is **L'Abonné**.
- iOS 17+. Local SwiftData store, no CloudKit.

---

Part of Jac's Atelier. © 2026 Jacques Gautreau.
