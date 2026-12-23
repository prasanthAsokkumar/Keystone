# Keystone

A native macOS app (SwiftUI, SwiftData) that keeps a Swiss household in order. Everything stays on the Mac; the
optional AI runs locally through Ollama.

- The app is in `src/KeystoneMac/`. Read its `CLAUDE.md` first: build, tests, translations, design and git rules.
- The iPhone app is in `src/KeystonePhone/` (S-073): `build.sh`, `strings.sh`, and KeystoneKit from the Mac app. Test it in the
  simulator with a Mac app on a /tmp store started with `APP_PAIR="Anna Meier"`. How they sync: `src/KeystoneMac/docs/PHONE-SYNC.md`.
- The Android app is in `src/KeystoneAndroid/` (S-074): Kotlin and Compose, its own code for the same format. `build.sh` runs tests
  and lint; its tools are in `~/Library/Developer/Keystone/android` (JDK, SDK, the `keystone` emulator). The emulator doesn't hear
  the Mac's Bonjour: `DebugPairing.kt` has the command to pair it.
- `src/firebase.sh` sends both phone apps to the owner's testers (Firebase App Distribution). App ids and emails are in
  `~/Library/Developer/Keystone/firebase.env`, never here. Sending is publishing: only when asked.
- `README.md` here lists every feature for people. Update it with each story that adds or changes one.
- `docs/screenshots/`: README pictures, always of the made-up Meier family.
- `.github/workflows/ci.yml` runs the unit tests on every push to `main`.

The earlier .NET/Avalonia app was removed on 16 December 2026. Its code, and the long description of its features and
pitfalls, are in the history: `git show c1ed251:CLAUDE.md`. Release v1.2.0 on GitHub is still that app. The import
(`EarlierKeystone.swift`) reads its database and must keep working.

## Swiss rules built in

- Retirement age 65, 3a withdrawal from 60, BVG minimum conversion rate 6.8%. Pillar 3a limits per year, with and
  without a pension fund: **update yearly** when new figures are published; the latest known year is reused until then.
- Tax tariffs of the federation, cantons and communes (S-077): **update yearly** with `src/KeystoneMac/tools/tax-rates.py <year>`,
  then fetch new reference results for `TaxTariffTests` and check the `quirks` in the script. The latest year is reused until then.
- Limits for party contributions, job training and support for someone in need, federation and cantons (S-088,
  `DeductionLimits.swift`): **check yearly** with the ESTV's Steuermäppchen named there.
- Least child and training allowances (S-081, `Entitlements.swift`): **check yearly**, with the links in `AppModel+Entitlements.swift`.
- Deductibles, their largest discount (70%) and cost sharing (S-085, `DeductibleCheck.swift`, `HealthCosts`): **check yearly** in
  October. The Federal Council wants to raise the lowest deductible to CHF 400; not in force for 2027.
- A cancellation must arrive by term end + 1 day − notice months − 1 day; renewing terms roll on once it has passed.
  Basic health insurance: by 30 November.
- Keep bills and receipts 5 years after paying, tax papers 10 years, letters 2 years; payslips, contracts and policies
  for good.
- QR-bills: SPC 0200; Swico S1 gives the invoice date (/11/) and the payment term (/40/ "0:30" is due in 30 days).
- Every Swiss rule shown carries a "guide, not advice" note.

## Data

| What | Where |
| --- | --- |
| The app's data | `~/Library/Application Support/KeystoneMac/`: never test against it |
| The earlier app's data | `~/Library/Application Support/Keystone/` and its documents folder: only ever read |
| Documents, Inbox, Backups, Deleted | `~/Documents/Keystone`, or the folder chosen in Settings |

## Working with the owner

- Privacy matters: no real names, family members, emails or financial data in code, tests, screenshots or commits.
  Use made-up people (Lukas, Anna, Sofia Meier). Scan for personal data before every push.
- Commit after each working change; push only when asked. GitHub: `prasanthAsokkumar/Keystone`, branch `main`.
- Explain results in plain language: what changed, what was verified, what wasn't.
- End a piece of work with the command to install it: `cd src/KeystoneMac && ./build.sh --open`.
- The owner reads the app in English and German; check that German texts fit (they are longer).
