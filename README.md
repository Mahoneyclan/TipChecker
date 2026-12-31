# TipChecker

## About the app

TipChecker is a free iPhone and iPad app for checking a friend's horse-racing tips against the odds and past form, then seeing how each tip did once the race is run.

- Browse Australian races for the tracks you choose, up to 3 days ahead.
- Mark your friend's tip and see how the market and recent form rate it.
- Once the race is run, the result fills in and History keeps score.
- Analysis only: TipChecker takes no bets. You need to be 18 or over, and to use your own free PuntersEdge key.

## How to get your free PuntersEdge key

TipChecker gets races, odds, form and results from PuntersEdge. You need your own free key. It takes about two minutes, and you don't need a card.

1. Go to [puntersedge.online/api/pricing](https://puntersedge.online/api/pricing) and choose **Get free API key**. You need to be 18 or over.
2. Choose the **Free** plan, not the Plus trial, which needs a card. Enter your email, tick that you accept their terms, and tap **Get free API key**. You can skip the other questions.
3. Open the email from PuntersEdge and tap the verification link. They'll then email you your key.
4. Copy the key from that email.
5. Come back to TipChecker and paste it in.

Your key is just for you, so please don't share it. The free plan gives 1,500 credits a month, starting again on the 1st. TipChecker stops at 50 credits a day unless you change the limit in Settings, so a month's credits last the month.

**Lost your key?** Sign in at [puntersedge.online/api/console](https://puntersedge.online/api/console) and choose **Email me a key**, then paste the new one in Settings.

## Get help

Questions, problems or ideas? Email **[mahoneyclanapps+tipchecker@gmail.com](mailto:mahoneyclanapps+tipchecker@gmail.com)**.

If you're reporting a problem, please include:

- what you were doing and what happened
- your iPhone or iPad model and iOS version
- the app version (shown at the bottom of the app's Settings)
- a screenshot, if it helps (please don't include your key)

**Please note:** I'm a novice developer and make this app as a hobby, in my spare time. I'm happy to help and I read every message, but replies and fixes may take a while, and some problems may be beyond what I can fix.

## Support the app

My apps are free. I make them as a hobby, so I can't promise regular updates or new features. If TipChecker is useful to you and you'd like to say thanks, you can shout me a coffee from the Support section in the app's Settings. It's completely optional, and the app works the same either way.

## Privacy

See the [privacy policy](PRIVACY.md).

Not affiliated with PuntersEdge.

---

# How it works (for developers)

A free iPhone app for checking a friend's horse-racing tips.

**What it's for:** before a race, see where the friend's tip ranks on the
odds and on recent form; after the race, record how it went; over time,
see whether the friend beats simply backing the favourite.

**Free, with nothing locked.** Each person uses their own free PuntersEdge key.
An optional **"Shout me a coffee"** section in Settings offers three consumable
in-app purchases (StoreKit 2) that unlock nothing; it hides itself when Apple
can't supply them. `TipChecker/TipChecker.storekit` lets them be tested from
Xcode without real money. Analysis only: no betting, bet placement or tote
dividends of any kind.

## What it does

- **Races** (redesigned 2026-11-08) — day buttons (yesterday, today, the
  next two days, and a calendar for others, with the chosen date shown); a "Next to start" strip with
  a countdown and whether the race is tipped; a card per course with a
  button per race (start time, or the winner once run; green with a star
  when tipped); and a line naming your tracks not racing and other courses
  that are, with "Show these too". The app's accent colour is racing green;
  orange always marks the friend's tip. The Tip Form tab is now "Tipster".
  Browse race meetings for any date from 30 days back to 3
  days ahead, filtered to whichever tracks you've selected in Settings.
  Days ahead come from Racing Australia's official race card (acceptances,
  published about two days out), with full fields and form, on any
  PuntersEdge plan. Odds appear once bookmakers open the race, usually the
  evening before.
  Today's card shows every race, not just what's left to run — PuntersEdge's
  live feed drops a race the moment it jumps, so already-run races are
  merged in from same-day results automatically (confirmed live: mid-
  afternoon, `/events` had only Randwick's last 3 races left, with races
  1-7 gone entirely rather than showing a result).
- **Australia only** (since 2026-11-29) — the app shows Australian racing
  only; the Countries setting (added 2026-11-08) was removed. Tips logged
  for overseas races before then stay in History; one not yet settled can
  be settled by hand with Settle Result.
  Settings › Tracks has an **All** switch that shows every Australian
  course that races, country tracks included (race history still imports
  from the chosen tracks only).
- **Race Detail** (redesigned 2026-11-08) — a course menu and a button
  per race at the top to move between races without going back; the race
  name, time, countdown, distance and class; an orange card with the
  friend's tip in plain words ("The market's favourite (1st of 10). Form
  ranks it 3rd of 8 with form. The market gives it about a 40% chance.");
  a card per runner with barrier, jockey, trainer, last starts ("90x12"),
  Win and Place prices with FAV on the favourite, Market/Form rank labels,
  "Won last start" / "Places often", and a "Set as friend's tip" button.
- **Sort runners** — Race Detail sorts the field by Number, Market or Form
  (and Result for a race already run) and remembers your choice; a race
  already run opens in finishing order. Scratched runners are always last.
- **Dual scoring** — every runner gets a Market rank (from the odds, or the
  recorded starting price for a past race) and a Form rank (recent-run
  history), shown separately, never blended.
- **Reference class** — races are grouped by weight condition × field size
  × distance; with imported history, Race Detail shows how often the
  favourite and 2nd favourite win races like this one.
- **Friend's tip** — tap a runner to flag it (tap another to change it;
  tap the tipped runner again, or Remove Tip, to remove it from the race
  and History after a confirmation); a one-line verdict states the
  conclusion at a glance (e.g. "Market #4 of 9, Form #2 of 6 with form; form rates it
  higher than the market does"), and, when both runners have form, a
  plain-English explanation of which runner actually had the better form and why.
  Reopening an already-tipped race restores the flagged runner from
  history instead of showing a blank slate.
- **Tipster** — a dedicated tab listing every horse your friend has
  tipped (the friend's tip is marked with an orange star, read out by
  VoiceOver), leading into the actual past-performance data behind it: recent
  form line, career stats, full past-run history, a plain-English verdict
  on whether the tip or the field's current top Form pick actually has
  the stronger form (same `FormComparisonExplainer` a live race uses),
  and every other field runner's own form line for direct comparison —
  reconstructed from the logged tip itself (`TipFormStubRace`), so it
  works without persisting a second copy of form data. History shows
  only the form *rank* captured at tip time; this is where you see the
  form itself.
- **History & Scoreboard** — flagging a tip logs it automatically; once a
  race settles, the Scoreboard compares your friend's strike rate against
  "always back the market favourite" and "always back the form favourite."
  Opening History also auto-settles any outstanding tip whose race has
  already been run — matched by track + the tipped runner's name, since
  live and settled races don't reliably share the same id — so a tip
  doesn't need to be manually re-typed in or its race screen reopened
  just to find out whether it won.
  The tab opens with a green scoreboard card (tips settled, won, placed,
  what the odds expected, and how the favourites did in the same races),
  then filter buttons (All / Needs a result / Upcoming) and the tips
  grouped by day. Each row shows the horse, course and race, price and
  market rank, and a Won / Placed / Lost / Scratched badge (icon and
  word), a countdown for races to come, or an "Enter result" button.
  Each settled tip also gets a **place result** (Won / Placed / Unplaced)
  from its finishing position and the field size at the jump, using the
  standard Australian rule: no places under 5 runners, 2 places for 5–7,
  3 places for 8 or more. The Scoreboard shows the friend's place rate
  alongside the win strike rates. A **scratched** tip is void: it shows as
  "Scratched" in History and is left out of all three strike rates.
  Tapping a logged tip opens **Settle Result** to enter or correct a result
  by hand (2nd place must be entered before 3rd; a failed save keeps the
  sheet open with a message).
  The ranks, market/form favourites and the tip's odds (with their source,
  shown in History as e.g. "$4.80, market 2nd", or "SP $4.80" for a starting price) are frozen when the tip
  is logged, so the Scoreboard judges the tip on what was known then.
  A value that hadn't loaded yet is filled in once it arrives, but only
  before the race starts. Picking a different runner takes a new snapshot.
  **How tips are measured** (since 2026-11-01):
  - Every settled tip counts, whenever it was logged, so lost history can
    be re-entered after the race.
  - The Friend tile shows both the **win rate** and the **place rate**.
  - "Market fav" is the plain market favourite (shortest price), not the
    price blended with race history.
  - A favourite that was scratched is left out of its baseline for that
    race, not counted as a loss; a dead heat for first counts as a win.
  - **Expected vs actual wins:** each tip's chance from its odds (bookmaker
    margin removed) is added up, e.g. "Odds expected 4.2 wins from 10 tips
    · Actual: 6". More actual wins than expected means the tipster beat the
    market. Only tips logged from 2026-11-01 have odds saved.
  - Under 30 counted tips the Scoreboard says it's too early to judge.
  - **Tipped races fill themselves in:** whenever the app opens or comes
    back to the front (at most every 15 minutes), each tipped race that
    hasn't run yet collects its odds and form, so a tip logged days ahead
    is still measured against the market without reopening its race. A
    failure shows a warning on History.
  - **Starting-price safety net:** if no odds were caught before the jump,
    the result's starting prices fill them in (History shows "SP $4.50"),
    as long as every starter has one.
- **Daily credit limit** — PuntersEdge charges 1 to 3 credits for each look-up,
  so the app keeps a daily limit (50 credits to start, which fits the
  free plan's 1,500 a month; change it in Settings between 50 and 500). Settings shows how many it has used today.
  At the limit, the app stops asking PuntersEdge until Sydney midnight and
  says so; races already looked at still work, because saved days are free.
  Auto-Import asks first and says what it can cost (up to 28 credits). The
  Races tab has a Refresh button instead of pull-down-to-refresh, so a
  stray swipe can't spend credits, and shows "Low" when fewer than 200
  credits remain.
- **First-run setup** — a new install with no PuntersEdge key opens a short
  welcome screen: what the app does, "How do I get a key?" steps, a field to paste a free key, and
  "Look Around with Sample Data". It's offered once (again after Delete
  All); the Races tab's sample-data notice and Settings reopen it. A key
  saved there or in Settings works at once, with no restart: every tab
  reloads and the app returns to the Races tab.
- **Settings** — one short page: the PuntersEdge key (Saved or None), then
  credits, today's use and the daily limit (live data only), then links to
  **Tracks**, **Race History** (Auto-Import) and **Advanced** (clear the
  results cache), then **Support TipChecker** (the optional coffees), then **Help and Contact** (opens the support page, with
  the support email and privacy policy) and the app's version, with Delete
  All My Data at the bottom. See also `SUPPORT.md`.
- **Delete All My Data** — in Settings, with a confirmation: removes every
  logged tip, imported history, cached results, saved credentials and
  settings, then returns the app to sample data and the setup screen.
  Reopen the app afterwards to finish.
- **Recovery screen** — if the History database ever can't be opened, the
  app offers Try Again or Start Fresh (the old database is moved to a
  backup folder, not deleted) instead of crashing.
- **Prediction vs. result** — opening a past race shows the market
  favourite, form favourite, your friend's tip, and the actual winner
  side by side, computed from the same scoring engines a live race uses.

## Data sources

One source, **[PuntersEdge](https://puntersedge.online/api)**, with a free
key (1,500 credits a month on the Free plan, checked 2026-12-26). Betfair was dropped on
2026-11-02: friends needed an 18+ betting account and an app key for it,
its keys are for personal betting only, and PuntersEdge covers the same
ground. Saved Betfair sign-in details are deleted on first launch.

| Data | PuntersEdge endpoint | Credits |
|---|---|---|
| Past days | `/results` (saved on the phone after the first fetch) | 2 per day |
| Today | `/events` merged with today's `/results` | 1 + 2 |
| Next 3 days, and every race's field | `/acceptances`, Racing Australia's card (reused for 30 minutes) | 2 per day |
| Odds | `/best-odds`, every race in the next 24 hours in one call (reused for 5 minutes) | 3 |
| Form | `/form`, the whole field in one call (reused until the app closes) | 3 per race |

### Which result wins

A result you type in Settle Result always wins and is never replaced
automatically; otherwise PuntersEdge's results. Details in ARCHITECTURE.md,
"Data sources".

Other sources were researched on 2026-11-01 (official Racing Australia data,
Punting Form, Goalserve and others); none fits a free app shared with
friends.

### Known API quirks (learned the hard way, all confirmed live)

- Most of a card has no country until the meeting is confirmed, so the
  app asks `/events` and `/best-odds` with `include_unresolved=true` and
  skips any race it can't read rather than failing the whole day.
- `venue_id` can be null (the provider's spec allows it). The app then
  builds the venue code from the name, and reads `/results` one race at a
  time, so one odd race can't hide every finished meeting from today's
  Races list (fixed 2026-11-07: only 2 courses were showing).
- The acceptance card uses Racing Australia's official venue names
  ("Royal Randwick", "Sportsbet Bundaberg") where the other feeds say
  "Randwick", "Bundaberg", and there's no shared venue code. Names match
  when every word of one is in the other (`VenueName`), and a saved tip
  finds its race by the tipped horse on that day (no two racing horses
  share a name). The card's start times are venue-local with no time zone;
  they're read as Sydney time, which can only be early, never late.
- A race on the card has no PuntersEdge id until a bookmaker lists it
  (about 16 hours before), so it's matched by venue, day and race number.
- `/results` sometimes returns `runners: null` (Racing Australia's fill
  pass hasn't completed) and occasionally `race_id: null` or
  `race_name: null` even on an otherwise complete race — all handled
  with fallbacks rather than crashing the whole day's decode. `/events`
  has shown the same `race_name: null` gap on individual races.
- Barrier numbers come back as either a JSON number or a numeric string,
  inconsistently — decoded leniently everywhere it appears.
- Settled results include each runner's starting price, which lets a past
  race get a genuine market rank via the same `MarketScoreEngine` a live
  race uses — no live feed required.
- Given this history, a "response wasn't in the expected format" warning
  has a **Details** disclosure naming the actual failing field and JSON
  path (see `NetworkError.technicalDetails`) instead of Swift's generic
  `DecodingError.localizedDescription` — copy that text verbatim when
  reporting a new parse failure. On-screen messages themselves are plain
  language and never show raw server output.
- A day's results can come back empty or only partially published
  (confirmed live on real cached data — a couple of entirely empty days,
  and one Saturday missing a venue) — `ResultsDiskCache` no longer caches
  an empty day permanently, and Settings has a "Clear Results Cache"
  button for the rarer partially-published case, since there's no way to
  tell it apart from a genuinely complete day after the fact.

## Architecture

See **[ARCHITECTURE.md](ARCHITECTURE.md)** for the layers, data flow and
key design decisions, and **[SECURITY.md](SECURITY.md)** for what data the
app holds and how it's protected (both reviewed 2026-11-29). In short:

```
TipChecker/
  App/            Entry point, environment/DI, UserDefaults-backed preferences
  Models/         Codable domain models, SwiftData models, bucket classifier
  Networking/     PuntersEdge client (actor) and decoders, Keychain, disk cache
  Persistence/    SwiftData container + versioned schema, import, auto-settle
  Scoring/        Market/Form engines, odds-source rule, base-rate store
  Views/          SwiftUI screens, organised by feature
```

- SwiftData for on-device persistence (tips, history, imported base-rate
  data) — no CloudKit, no sync, single device by design. Schema is
  versioned (currently V5; frozen `TipCheckerSchemaV1` to
  `TipCheckerSchemaV4` + `TipCheckerMigrationPlan`) so upgrades
  survive without losing history. Any change to an `@Model`'s stored
  properties needs a new `VersionedSchema` plus a migration stage in
  `PersistenceController.swift`. A new stored property
  also needs a default value at its declaration (not just in `init`) so
  the migration can backfill existing rows; without one the store fails
  to open on every launch.
- Network clients are Swift `actor`s conforming to `Sendable` protocols
  (`RaceCalendarProviding`, `MarketOddsProviding`, `FormDataProviding`,
  `RaceFieldProviding`), so credential/session state is safely isolated.
- `AUCalendar` is the single shared `Australia/Sydney` calendar/timezone —
  both the date picker and the PuntersEdge client reason in it, so a
  device set to a different timezone (or Sydney's own October DST gap)
  can't pick a UI date that the network layer silently resolves to a
  different day. Race list loads are also tagged with a generation token
  (`RaceSelectorViewModel.loadToken`) so a slower load for a date you've
  since navigated away from can never overwrite what's on screen for the
  date you're actually looking at.
- `RaceClassifier` is the single function both the historical importer and
  the live scoring pipeline use to bucket a race — they can't drift apart.
- Settled-results data is cached permanently on disk (`ResultsDiskCache`)
  since a published result never changes — a calendar day is fetched, and
  billed, once ever rather than once per app session.
- API keys live in the Keychain (`APICredentials`/`KeychainStore`),
  entered once in setup or Settings › PuntersEdge Key (key fields start
  empty and have a Paste button; leaving one empty keeps the saved value.
  Spaces and line breaks around a pasted key are removed on save, a key
  pasted twice is refused, and Settings shows each saved key's length,
  and, for keys of 30 characters or more, its start and end, so it can be compared with the provider's console) and stored this-device-only
  (never restored to another phone from a backup). Nothing secret is bundled with
  the app (see SECURITY.md); a fresh install, or a new simulator, needs the
  credentials typed in again.

## Building

Requires Xcode with the iOS 17 SDK or later, and
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```
xcodegen generate
open TipChecker.xcodeproj
```

Set your development team in Xcode's Signing & Capabilities (or in
`project.yml`, `DEVELOPMENT_TEAM`), add your PuntersEdge key in the
first-run setup screen (or Settings › PuntersEdge Key), and run.

For a TestFlight upload, raise `CURRENT_PROJECT_VERSION` (the build number)
in `project.yml` and run `xcodegen generate` first; `Info.plist` reads the
version and build number from there. App Store Connect refuses a build
number it has already seen. The build should finish with no warnings
(clean as of 2026-11-29).


## Tests

```
xcodebuild test -project TipChecker.xcodeproj -scheme TipChecker \
  -destination 'platform=iOS Simulator,id=<simulator UDID>' -only-testing:TipCheckerTests
```

Use the simulator's UDID (`xcrun simctl list devices available`) rather
than its name; several simulators share a name across iOS versions.
Tests use Swift Testing, so xcodebuild prints "Executed 0 tests" — the
real count is the "Test run with N tests" line.

156 unit tests in 31 suites plus 4 UI tests (last run 2026-12-30) cover:

- the race-bucket classifier and its boundaries (`RaceClassifierTests`);
- two base-rate calculation regressions (`BaseRateStoreTests`);
- the win/place rules, dead heats, legacy records and the V1 → V2 store
  migration (`PlaceResultTests`);
- Keychain save, overwrite, delete, the this-device-only setting, trimming of pasted keys,
  refusing a key pasted twice, the saved-key summary and empty
  secret fields keeping the saved value
  (`KeychainStoreTests`, using throwaway item names);
- plain error messages never containing server output, and capped
  details (`NetworkErrorTests`);
- the test host using sample data only (`AppEnvironmentTests`);
- network timeouts, User-Agent and no disk caching (`NetworkSessionTests`);
- market ranking and tolerance of duplicate runners (`MarketScoreEngineTests`);
- Delete All My Data and fresh-install detection (`DataEraserTests`);
- moving an unreadable store to a backup folder (`StoreRecoveryTests`);
- the PuntersEdge client against made-up sample responses, offline:
  today vs past days, caching, odds and errors (`PuntersEdgeClientTests`),
  and the race card, field form, odds matching and matching venues and
  tips across feeds (`PuntersEdgeCardTests`);
- the Races tab's error message (`RaceSelectorViewModelTests`);
- form scoring and the form comparison (`FormScoringTests`);
- auto-settlement and historical import (`SettlementAndImportTests`);
- Settle Result input checks and ordinal labels such as "21st"
  (`SettleResultInputTests`);
- the frozen "at tip" snapshot and finding a race's saved tip after it has
  run (`TipRecordSyncTests`);
- scratched tips: settlement, Scoreboard counts and the V2 → V3 store
  migration (`ScratchedTipTests`);
- a typed result never replaced automatically (`SourcePrecedenceTests`);
- how tips are measured: re-entered tips counting, scratched and
  dead-heat favourites, win and place percentages,
  expected wins, the odds saved with a tip, and the V4 → V5 store
  migration (`TipMeasurementTests`);
- the starting-price safety net and tipped races filling themselves in
  (`TippedRaceTests`);
- failures reported rather than hidden, and odd provider data (unknown
  distance or race type) (`FailureAndDataEdgeTests`);
- Race Detail loading, tips, the verdict line and record building
  (`RaceDetailViewModelTests`), and its runner sort orders
  (`RunnerSortOrderTests`);
- Settings: saving credentials, its messages, the imported-race count,
  Auto-Import, track selection and the daily limit, with a fake credential store
  (`SettingsModelTests`);
- the Tipster tab loading form once and retrying after a failure, and the
  field it rebuilds from a logged tip (`TipFormListViewModelTests`);
- in the UI (`TipCheckerUITests`): launch, logging a tip then settling it
  (and the Scoreboard counting it), Delete All asking first, and the calendar
  offering the last day ahead.

The App Store screenshots are taken by a separate scheme, `TipCheckerScreenshots`,
which isn't part of the tests.

Fixtures live in `TipCheckerTests/Fixtures/` (see its README). To refresh
the PuntersEdge samples, run `Scripts/capture_puntersedge_samples.sh` in
the Terminal app (it asks for the key without showing it; about 8 credits).

The unit tests run inside the app, but the app detects this and uses the
sample (mock) providers and an empty in-memory database: a test run never
reads your credentials, spends PuntersEdge credits or touches saved
history. The UI tests do the same by launching with `-useMockData`
(Debug builds only).

## Known issues

Security items are tracked in SECURITY.md ("Known remaining risks").
Still open (from the round 5 review, 2026-10-26):

- Tipster rates a tip logged for a race of unknown distance as a sprint
  (it uses the bucket saved with the tip).
- Tipped races fill themselves in only while the app is open; a tip whose
  odds were never caught is measured at the starting price instead.
- A venue the card names with no word in common with the other feeds
  (for example, if "The Valley" were used for Moonee Valley) won't pass the
  track filter on days ahead; on race day it shows as usual.
- Tips logged before 2026-11-02 have no race number saved, so Tipster
  can't look up form for one whose race had no PuntersEdge id.

Races whose type PuntersEdge doesn't state (common for past races, which
only carry a name) show as **Unclassified** and are grouped with handicaps
for the favourite-win history.

## Licence

© 2026 Mahoneyclan. This is free software, released under the [GNU General Public License v3.0](LICENSE)
(GPL-3.0). You may share and change it under that licence; it comes with no warranty.
