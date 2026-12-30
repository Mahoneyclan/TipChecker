# TipChecker security

Free app; each person uses their own free PuntersEdge key. Last reviewed
2026-12-26 (App Store 1.0).

## What data the app holds

| Data | Where | Protection |
|---|---|---|
| PuntersEdge API key and account email | Keychain (`KeychainStore`, service `com.mahoney.TipChecker`) | `AfterFirstUnlockThisDeviceOnly`: never restored to another device; items from older builds are upgraded at launch |
| Betfair app key, username, password saved by builds before 2026-11-02 | Keychain, until the next launch | Deleted at every launch (`APICredentials.deleteLegacyBetfairCredentials`) and by Delete All My Data |
| Logged tips and results (`TipRecord`), imported race history (`HistoricalRaceResult`) | SwiftData store in Application Support | iOS default data protection (until first unlock after restart); included in backups |
| Cached settled results (public race data) | `Application Support/PuntersEdgeResultsCache/*.json` | Written with `completeFileProtectionUntilFirstUserAuthentication`; kept in backups on purpose (re-fetching costs credits) |
| Track selection and the All-tracks switch, setup-screen-seen flag, the old Countries choice (no longer read since 2026-11-29; cleared by Delete All My Data), last-seen credits count, the PuntersEdge plan's reach in hours (no longer used; cleared by Delete All My Data), the daily credit limit and today's credit count, install-launched flag (plus a seeding flag left by builds before 2026-10-23, read to recognise an existing install) | UserDefaults | None needed (not sensitive) |
| Old `Secrets.local.plist` (developer credentials, no longer used) | Deleted by the owner on 2026-10-23, after briefly sitting in iCloud-synced `~/Documents` — see risks | Still excluded in `project.yml` and gitignored, as a safety net |

No analytics, tracking or third-party SDKs. No data leaves the phone except
requests to `api.puntersedge.online`, over HTTPS (ATS on, no exceptions).
The optional coffees ("Shout me a coffee") are bought through Apple
(StoreKit): consumables, finished after Apple verifies them, with nothing
stored by the app and nothing unlocked.
Since 2026-11-02 no password is held or sent anywhere: the only credential
is the PuntersEdge key, sent as a request header.

## How it's protected

- Credentials are read only through `APICredentials`; nothing else touches
  Keychain keys. Saves update in place (a failed save never deletes the
  old value) and failures are shown in Settings ("Couldn't save
  credentials"). Covered by `KeychainStoreTests`.
- Credentials are entered by hand in Settings. The key and email are
  trimmed of surrounding spaces and line breaks on save (a pasted key with
  a hidden trailing space is rejected with HTTP 401). The key field starts
  empty (the saved key is never loaded back into a field); an empty one
  keeps the saved key. A key that is the same text twice is refused
  before anything is saved. Settings shows the saved key's length and, for
  keys of 30 characters or more, its first 8 and last 7 characters only. Nothing secret is bundled
  with the app: the old `SecretsSeeder` auto-fill was removed (2026-10-23)
  and `project.yml` excludes `Secrets.local.plist` from the app target.
- `.gitignore` covers `Secrets.local.plist`, `*.xcconfig`, `.env*` and key or
  signing files (`*.p8`, `*.p12`, `*.pem`, `*.key`, `*.mobileprovision`);
  git history has never contained a secret.
- Error messages on screen are plain language; raw server bodies and JSON
  paths appear only behind a collapsed "Details" disclosure, capped at 500
  characters (`NetworkError.technicalDetails`, covered by `NetworkErrorTests`).
- Tests never use real credentials, live services or saved data: the
  unit-test host, and UI tests launched with `-useMockData`, get mock
  providers and an in-memory store (`AppEnvironment.usesIsolatedTestData`,
  covered by `AppEnvironmentTests` and the UI test). The launch argument
  is honoured only in Debug builds.
  `KeychainStoreTests` uses throwaway item names only.
- All requests go through `NetworkSession.shared`: ephemeral (no on-disk
  URL cache or cookies), 20 s request / 60 s overall timeouts, and an
  honest `TipChecker/<version> (personal iOS app)` User-Agent.
- `Resources/PrivacyInfo.xcprivacy` declares no tracking, no collected
  data, and UserDefaults use for the app's own settings (reason CA92.1).
  The PuntersEdge key goes only to PuntersEdge, on the user's own account.
- The app never shows or opens bookmaker links (PuntersEdge's odds include
  them; they are ignored), in line with "analysis only".
- **Spending limit:** every PuntersEdge request is counted against a daily
  limit (default 100, set in Settings, 50 to 500) before it is sent; at the
  limit nothing is sent until Sydney midnight (`PuntersEdgeDailyLimit`,
  covered by `PuntersEdgeDailyLimitTests`). Auto-Import asks first and
  shows its cost; the Races tab reloads only from a Refresh button.
- **Delete All My Data** (Settings, with confirmation) removes every tip,
  imported result, cached result, Start Fresh backup folder, credential
  and preference, and reports any step that fails
  (`DataEraser`, covered by `DataEraserTests`).
- Keychain items survive deleting the app, so the first launch of a fresh
  install deletes any leftover credentials
  (`AppPreferences.consumeIsFreshInstall`). Installs from builds before
  2026-10-23 are recognised by their old UserDefaults flag (written by Debug
  builds) and keep theirs.
- A store that can't be opened or migrated no longer crashes the app:
  `StoreLoader` shows `StoreRecoveryView` (Try Again, or Start Fresh,
  which moves the old store to `Application Support/StoreBackup-<date>`
  all-or-nothing, rather than deleting it; covered by `StoreRecoveryTests`).
- Test fixtures contain no credentials. `Scripts/capture_puntersedge_samples.sh`
  reads the key from a hidden prompt and hands it to curl on stdin
  (`curl -K -`), so it is never a command-line argument visible to `ps`, and
  never written to a file. Raw responses go outside the repo for review
  before anything becomes a fixture.
- No logging (`print`, `NSLog` or `Logger`) anywhere in the app.
- No web views, URL schemes, permissions or entitlements. Two fixed https
  links open in Safari (PuntersEdge sign-up and account pages on the setup and key screens, and
  Settings › Help and Contact, the public support page); the app never
  opens a link taken from downloaded data.

## Known remaining risks

This section is the tracker.

**Accepted (owner decision, 2026-10-23):** builds before 2026-10-23
contained `Secrets.local.plist` with the real Betfair and PuntersEdge
credentials. They were not rotated. That is safe only as long as no such
build (an `.app`, archive or `.ipa`) ever left the owner's Mac or iPhone;
if one did, change the Betfair password and PuntersEdge key. (The app no
longer uses Betfair, but the account itself still exists.) Reinstalling
from Xcode replaces the old bundle on the iPhone.
**Checked 2026-11-29:** every TestFlight build went only to the owner, so
no build holding the key left the owner's devices.

| Severity | Risk |
|---|---|
| Low | The old credentials plist was in iCloud-synced `~/Documents` for part of 2026-10-23 before being deleted; iCloud's 30-day Recently Deleted window has since passed, but a copy could remain on a synced device, and the keys were never rotated. Fix: change the PuntersEdge key (free) to close this for good. |
| Low (accepted) | Credentials bundled in builds before 2026-10-23 were not rotated; checked 2026-11-29 that no such build left the owner's devices (see above). |
| Low | Fresh-install detection recognises older installs by a flag only Debug builds wrote; an install built for Release before 2026-10-23 would lose its saved credentials once on upgrade (none is known to exist). |
| Info | Betfair sign-in details saved by builds before 2026-11-02 stay in the Keychain until the first launch of a newer build, which deletes them. |
