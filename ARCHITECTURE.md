# TipChecker architecture

A single-target SwiftUI app (iOS 17+, Swift 6 strict concurrency, no
third-party packages, no backend). Everything runs on the phone; the only
network traffic goes to PuntersEdge (Betfair was dropped on 2026-11-02).

## Layers

```
Views (SwiftUI screens + @MainActor @Observable view models)
   │  read providers from AppEnvironment, models via SwiftData @Query
   ▼
Scoring (pure functions: MarketScoreEngine, FormScoreEngine,
         BaseRateStore, ScoreboardStats, FormComparisonExplainer)
   ▲
   │  domain models (Meeting, Race, Runner — Codable value types)
   │
Networking (actors behind protocols)        Persistence (SwiftData)
  PuntersEdgeClient (+Card, +Odds, +Form)     TipRecord, HistoricalRaceResult
    ─ ResultsDiskCache                        PersistenceController (V1 → … → V5)
  APICredentials ─ KeychainStore              HistoricalImportService
  MockProviders                               TipRecordSettlementService
                                              TippedRaceRefresher
```

| Folder | Responsibility |
|---|---|
| `App/` | Entry point (no setup beyond the environment and container), `AppEnvironment` (chooses real vs mock providers once at launch), `AppPreferences` (UserDefaults) |
| `Models/` (top level) | `AUCalendar`, `Ordinal` (shared 1st/2nd/21st text), `SettleResultInput` (Settle Result rules), `TipFormStubRace`, `ResultSource`, `VenueName` (matching venues the feeds spell differently) |
| `Models/Domain` | Provider-neutral `Meeting` / `Race` / `Runner` / `MarketPrice` / `FormRecord` |
| `Models/Bucketing` | Reference-class buckets and `RaceClassifier`, the only way to build one |
| `Models/Persistence` | SwiftData `@Model`s |
| `Networking/` | Provider protocols (`Providers.swift`); `PuntersEdgeClient` (calendar and results) with `+Card` (acceptance card, fields), `+Odds` and `+Form`; wire types (`PuntersEdgeWire`, `PuntersEdgeCardWire`), mappers (`PuntersEdgeMapper`, `PuntersEdgeCardMapper`) and `PuntersEdgeDailyLimit` (checked before every request); Keychain, network session, results disk cache, mocks |
| `Persistence/` | Schema versions and migration plan, `StoreLoader` (open/recover the store), historical import, auto-settlement, `TippedRaceRefresher` (odds and form for tipped races before they run), `DataEraser` |
| `Scoring/` | Stateless ranking and estimation logic — no I/O |
| `Store/` | `CoffeeStore`: the optional "Shout me a coffee" purchases, behind the `CoffeeShop` protocol so the rules are tested without the App Store |
| `Views/` | One folder per tab/feature, plus shared `Components/`. `RaceDetailViewModel` is split into loading/scoring, `+Summary` (verdict, result summary, form comparison) and `+History` (building and syncing the `TipRecord`). Settings is a one-screen main page (credits, optional coffees, Help and Contact link, version, Delete All) linking to Accounts, Tracks, Race History and Advanced pages, all sharing one `SettingsModel` for state and actions, with credentials behind `SettingsCredentialStore` so its rules are tested without the Keychain |

## Providers

Views and view models depend only on the protocols in
`Networking/Providers.swift`:

| Protocol | Live implementation | Purpose |
|---|---|---|
| `RaceCalendarProviding` | `PuntersEdgeClient` | Meetings per Sydney day: past days settled, today live, the next 3 days from the card |
| `MarketOddsProviding` | `PuntersEdgeClient+Odds` | Best bookmaker price by runner number |
| `FormDataProviding` | `PuntersEdgeClient+Form` | The field's recent runs, as of the race's start |
| `RaceFieldProviding` | `PuntersEdgeClient+Card` | The full field for a race listed with scratchings only |
| `ResultsCacheClearing` | `PuntersEdgeClient` | Settings' "Clear Results Cache" |

`AppEnvironment.bootstrap()` uses the live client when a PuntersEdge key is
in the Keychain, and `MockProviders` otherwise (and in previews). Runner
number (saddlecloth) is the join key across endpoints. Races are matched by
PuntersEdge race id, else by day, race number and venue (`VenueName`); a
saved tip finds its race by id, else the tipped horse on that day, else race
number and venue (`TipRecord.isLogged(for:)`).

## Data sources

Everything comes from PuntersEdge (owner's decision, 2026-11-02: friends
need only one free key). Which endpoint supplies what:

| Data | Endpoint | Where |
|---|---|---|
| Past days | `/results`, cached on disk permanently | `PuntersEdgeClient.settledRaces` |
| Today | `/events` (exact times, scratchings, ids) merged with today's `/results` | `PuntersEdgeClient.todaysRaces` |
| Next 3 days | `/acceptances`, Racing Australia's card (cached 30 min) | `PuntersEdgeClient+Card` |
| Field | The day's card, matched to the race; overseas races from the odds list | `PuntersEdgeClient.fieldRunners(for:)` |
| Odds | `/best-odds`, every race in the next 24 hours in one call (cached 5 min) | `PuntersEdgeClient+Odds` |
| Form | `/form`, the field's runs before the race's start (cached for the launch) | `PuntersEdgeClient+Form` |
| Result | Typed in Settle Result, never replaced; else `/results` | `ResultSource`, `TipRecord.applyResult`, `TipRecord.merge` |

The app shows Australian racing only (owner, 2026-11-29):
`AppPreferences.selectedCountries` is fixed to `[.australia]` and the
Settings › Countries screen is gone. The country handling below stays so
overseas tips logged before then still read correctly. Countries
(`RacingCountry`) go to `/events`, `/results` and `/best-odds` as one `country` value
("AU,GB"). `/results` is paged (200 a page, at most 3). Racing Australia's
card, form and race history are Australian only, so overseas races get odds
and results only. Overseas meeting keys and made-up race ids carry a country
prefix ("gb-ascot-…") so same-named courses stay apart; Australian keys are
unchanged. The Races tab filters with `RaceListFilter`.

The card's start times are venue-local with no time zone; they're read as
Sydney time, which is never later than the true start (every Australian zone
is at or behind Sydney's), so "before the start" never errs towards
hindsight.

## How tips are measured

`ScoreboardStats` counts every settled tip that wasn't scratched, whenever
it was logged (lost history is re-entered by hand after the race). The
friend's tile shows win and place rates. The market favourite is the
price favourite (`MarketScore.marketRank` 1). A scratched favourite is void
for that race. Expected wins add up `TipRecord.tipMarketProbabilityAtTip`
(the tip's margin-free chance when chosen). `TippedRaceRefresher` fills that
in for tipped races before they run, whenever the app comes to the front;
whatever it misses, `TipRecord.applyResult` fills from the starting prices
when every starter has one (`marketFromStartingPrice`).

## Main flows

1. **Races tab** — `RaceSelectorViewModel.load()` asks the calendar provider
   for the selected Sydney day. A generation token discards results that
   arrive for a date the user has already left. The picker reaches 3 days
   ahead (`PuntersEdgeClient.maximumDaysAhead`).
2. **Race Detail** — `RaceDetailViewModel.load()`:
   live race → seed the field from the card if it has scratchings only →
   odds → market scores → form; imported history gives the
   reference-class note (how often favourites win races like this). A settled race skips all live calls and scores from its
   recorded starting prices.
3. **Logging a tip** — tapping a runner sets the tip. Whenever the tip or
   scores change, `RaceDetailView` asks
   `RaceDetailViewModel.syncRecord` to create or update the race's single
   `TipRecord` (no Log button). The form comparison shown there and on Tip
   Form comes from one place, `FormComparisonExplainer.explainAgainstTopPick`.
4. **Auto-settle** — opening History runs
   `TipRecordSettlementService.settleOutstanding`, matching unsettled tips
   from past days to settled races with `TipRecord.isLogged(for:)`.
   Opening the app (or bringing it to the front, at most every 15 minutes)
   runs `TippedRaceRefresher.refreshUpcoming`, which loads each tipped,
   not-yet-run race the way Race Detail does and syncs its tip.
5. **Delete all my data** — Settings calls `DataEraser.eraseAll`, which
   empties the store, the results cache, the Keychain, preferences and any
   Start Fresh store backups.
6. **Historical import** — Settings' Auto-Import scans the last 14 days at
   the selected tracks and stores each winner's market rank as a
   `HistoricalRaceResult`, which `BaseRateStore` aggregates per bucket.

## Key decisions

- **Two separate ranks, never blended.** Market and Form are shown side by
  side. The Market rank is from the price alone; imported history is
  shown as context, never mixed into a rank.
- **One classifier.** `RaceClassifier` is used by both the importer and the
  live pipeline, so stored and live buckets always agree.
- **Sydney time everywhere.** `AUCalendar` is the single calendar for
  networking, import and the UI.
- **Credits are scarce.** Settled days are cached permanently on disk
  (`ResultsDiskCache`); empty days are never cached.
- **No crash on a bad store.** `StoreLoader` opens the store at launch; on
  failure the app shows `StoreRecoveryView` instead of the tabs.
- **Versioned SwiftData schema.** Every stored-property change adds a new
  `VersionedSchema` and a migration stage; V1–V4 are kept frozen in
  `TipCheckerSchemaV1.swift` to `TipCheckerSchemaV4.swift` (V3 added
  `TipRecord.tipScratched`; V4 the tip's odds and source, the favourites'
  results and the result's source; V5 the race number and
  `marketFromStartingPrice`).
- **The "at tip" snapshot is frozen.** `TipRecord.merge(_:raceHasStarted:)`
  decides what a re-sync may change; `TipRecord.isLogged(for:)` finds a
  race's record across feeds that use different ids and venue names.
- **One network session.** `NetworkSession.shared` (ephemeral, 20 s
  request timeout, app User-Agent) is the client's default.
- **Concurrency.** The API client is an actor (its caches are isolated). View models and SwiftData access are `@MainActor`.

## Tests

`TipCheckerTests` (Swift Testing) replays stored API responses through
`StubURLProtocol` (the client takes an injectable session, credentials,
cache folder and clock), and covers the API client, the race card, odds and
form against samples captured live, form scoring,
settlement, import, the Race Detail view model, the classifier,
base-rate aggregation, market ranking, venue matching, Scoreboard
counts, the starting-price safety net, the tipped-race top-up, place
rules, the V1 → V5 and V4 → V5 migrations, the "at tip" snapshot and record matching, scratched tips,
failure reporting, the Keychain wrapper, error messages, the network session
settings, the test-host isolation, data erasure and fresh-install
detection, store recovery, Settle Result input checks with ordinal
labels, the Settings model, the Tipster loader, the plan's reach and the
Races tab's loading rules.
The unit-test host runs on mock providers and an in-memory store
(`AppEnvironment.usesIsolatedTestData`), so tests never hit the network.
`TipCheckerUITests` (launched with `-useMockData` for the same isolation)
covers launch, logging a tip and settling it, and the Delete All
confirmation (Cancel only: confirming would wipe the simulator's shared
Keychain, cache and preferences). The project is generated from
`project.yml` with XcodeGen.
