// PuntersEdgeClient.swift
// TipChecker · Networking
//
// PuntersEdge client: the race calendar and settled results. The race
// card, odds and form are in the `PuntersEdgeClient+…` files.

import Foundation

/// PuntersEdge: the app's only data provider. Simple `X-API-Key` header
/// auth, REST/JSON. Where each kind of data comes from:
/// - **Calendar:** past days from `/results`; today from `/events` (exact
///   start times, scratchings) merged with today's `/results`; the next
///   `maximumDaysAhead` days from Racing Australia's acceptance card
///   (`/acceptances`, see `PuntersEdgeClient+Card.swift`).
/// - **Field:** the acceptance card (today's `/events` lists scratchings only).
/// - **Odds:** `/best-odds` for every race in the next 24 hours, in one call
///   (`PuntersEdgeClient+Odds.swift`).
/// - **Form:** `/form`, the whole field in one call (`PuntersEdgeClient+Form.swift`).
///
/// An actor because it keeps in-memory caches shared by concurrent requests.
actor PuntersEdgeClient: RaceCalendarProviding, MarketOddsProviding, RaceFieldProviding, FormDataProviding, ResultsCacheClearing {
    /// How many days ahead races are listed: Racing Australia publishes
    /// acceptances about two days out, and PuntersEdge serves the card up
    /// to three days ahead on every plan.
    static let maximumDaysAhead = 3

    private let session: URLSession
    // Force-unwrap is safe: compile-time constant, valid URL.
    private let baseURL = URL(string: "https://api.puntersedge.online")!

    /// In-memory L1 cache for this actor's lifetime (avoids disk I/O
    /// within a session); `diskCache` is the L2 that actually matters
    /// for credits, since it survives across app launches — see
    /// `ResultsDiskCache`'s doc comment for why that distinction is the
    /// whole point.
    private var settledRacesCache: [String: [Race]] = [:]
    private let diskCache: ResultsDiskCache
    private let apiKey: @Sendable () -> String?
    private let recordCreditsRemaining: @Sendable (Int) -> Void
    private let usageMeter: PuntersEdgeUsageMeter
    /// The countries to ask for, read on every request so a change in
    /// Settings › Countries applies straight away. Internal for the
    /// `PuntersEdgeClient+…` files.
    let countries: @Sendable () -> Set<RacingCountry>
    /// The current time; internal so the `PuntersEdgeClient+…` files can read it.
    let now: @Sendable () -> Date

    // MARK: - Caches used by the PuntersEdgeClient+… files
    //
    // In memory only, for this launch. Why: each request costs credits, and
    // opening several races (or the tipped-race top-up) would otherwise ask
    // for the same card, odds or form again and again.

    /// Acceptance cards by Sydney day (`yyyy-MM-dd`), with when each was fetched.
    var cardCache: [String: (fetchedAt: Date, card: PEAcceptances)] = [:]
    /// The latest best-odds pull for the next 24 hours, with when it was fetched.
    var oddsCache: (fetchedAt: Date, races: [PEBestOddsRace])?
    /// Form by race id.
    var formCache: [String: [Int: FormRecord]] = [:]

    /// Every dependency is injectable so tests can run offline, with a
    /// throwaway cache folder, and without reading the real Keychain or
    /// writing real preferences. The defaults are what the app uses.
    ///
    /// - Parameters:
    ///   - session: The URL session for requests.
    ///   - diskCache: Permanent cache of settled days.
    ///   - apiKey: Supplies the PuntersEdge key (default: the Keychain).
    ///   - recordCreditsRemaining: Receives each response's credits count
    ///     (default: `AppPreferences`).
    ///   - usageMeter: Counts requests against the daily limit
    ///     (default: `AppPreferences`).
    ///   - countries: The countries to show (default: `AppPreferences`).
    ///   - now: The current time, which decides live vs settled days.
    init(
        session: URLSession = NetworkSession.shared,
        diskCache: ResultsDiskCache = ResultsDiskCache(),
        apiKey: @escaping @Sendable () -> String? = { APICredentials.puntersEdgeAPIKey },
        recordCreditsRemaining: @escaping @Sendable (Int) -> Void = { AppPreferences.lastKnownPuntersEdgeCreditsRemaining = $0 },
        usageMeter: PuntersEdgeUsageMeter = .saved,
        countries: @escaping @Sendable () -> Set<RacingCountry> = { AppPreferences.selectedCountries },
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.session = session
        self.diskCache = diskCache
        self.apiKey = apiKey
        self.recordCreditsRemaining = recordCreditsRemaining
        self.usageMeter = usageMeter
        self.countries = countries
        self.now = now
    }

    /// Backs Settings' "Clear results cache" — the manual escape hatch
    /// for the one day `ResultsDiskCache` can't self-heal (a
    /// partially-published meeting cached before every venue was in).
    ///
    /// - Throws: The file error if a cached day couldn't be deleted.
    func clearResultsCache() async throws {
        settledRacesCache = [:]
        try await diskCache.clearAll()
    }

    /// Past days come from `/results`, today from `/events` plus today's
    /// results, and the next `maximumDaysAhead` days from the acceptance card.
    ///
    /// - Parameter date: Any instant on the wanted Sydney day.
    /// - Returns: Meetings sorted by track.
    /// - Throws: `NetworkError.notPublishedYet` for a day further ahead (no
    ///   credit spent); other `NetworkError`s on missing key, HTTP or
    ///   decoding failures.
    func meetings(on date: Date) async throws -> [Meeting] {
        let calendar = AUCalendar.calendar
        let targetDay = calendar.startOfDay(for: date)
        let today = AUCalendar.startOfDay(for: now())
        let daysOut = calendar.dateComponents([.day], from: today, to: targetDay).day ?? 0

        let races: [Race]
        switch daysOut {
        case ..<0: races = try await settledRaces(onDay: targetDay)
        case 0: races = try await todaysRaces(onDay: targetDay, calendar: calendar)
        // The card is Racing Australia's, so only Australia has days ahead.
        case 1...Self.maximumDaysAhead:
            races = countries().contains(.australia) ? try await cardRaces(onDay: targetDay) : []
        default: throw NetworkError.notPublishedYet
        }
        return group(races)
    }

    /// Today's races from `/events`, asked for by date. `include_unresolved`
    /// because, per PuntersEdge, most of an Australian card has no country
    /// until its meeting is confirmed, so `country=AU` alone can miss most
    /// races. The track filter on the Races tab drops any foreign races
    /// this lets in.
    ///
    /// Why it also merges `/results`: `/events` drops a race once it has
    /// started, so a race tipped this morning would vanish until tomorrow.
    /// Today's results bypass the disk cache because they are still being
    /// filled in and must not be frozen half-published.
    private func todaysRaces(onDay targetDay: Date, calendar: Calendar) async throws -> [Race] {
        let query = [
            "categories": "horse", "country": countryQuery, "include_unresolved": "true",
            "date": Self.resultsDateFormatter.string(from: targetDay),
        ]
        let events = try await get(path: "/v1/racing/events", query: query, as: LossyArray<PEEvent>.self).elements
        var races = events
            .filter { calendar.startOfDay(for: $0.startTime) == targetDay }
            .map { PuntersEdgeMapper.race(from: $0) }

        guard let settledToday = try? await settledRacesUncached(onDay: targetDay), !settledToday.isEmpty else {
            return races
        }
        // Settled takes precedence over live for the same race (track +
        // race number, since PEEvent/PEResultRace don't share an id
        // format) — a race /events still lists as upcoming but that has
        // in fact already jumped should show its real result, not a
        // stale scratchings-only field.
        // Country in the key: course names repeat across countries.
        func key(_ race: Race) -> String { "\(race.racingCountry?.rawValue ?? race.country ?? "")|\(race.track)|\(race.raceNumber)" }
        var byKey = Dictionary(races.map { (key($0), $0) }, uniquingKeysWith: { _, latest in latest })
        for settled in settledToday {
            byKey[key(settled)] = settled
        }
        races = Array(byKey.values)
        return races
    }

    /// `/v1/racing/results` takes a `date` (yyyy-MM-dd) parameter. Coverage isn't a fixed
    /// rolling window either; each race's own `coverage_from` suggests
    /// results only exist from whenever PuntersEdge started tracking
    /// odds for it, so an empty result for an older date reflects "not
    /// tracked", not necessarily "nothing raced that day".
    private func settledRaces(onDay date: Date) async throws -> [Race] {
        let key = cacheKey(forDay: date)
        if let cached = settledRacesCache[key] { return cached }
        if let onDisk = await diskCache.read(dateKey: key) {
            settledRacesCache[key] = onDisk
            return onDisk
        }

        let races = try await settledRacesUncached(onDay: date)
        settledRacesCache[key] = races
        // An empty day must not be cached permanently — PuntersEdge's feed
        // can still be mid-publish (confirmed live: some Saturdays come
        // back entirely empty when checked before the day settles). A
        // partially-published day (missing venues) can't be detected and
        // *is* cached; Settings' "Clear results cache" is the way out.
        guard !races.isEmpty else { return races }
        await diskCache.write(dateKey: key, races: races)
        return races
    }

    /// The actual `/results` fetch, with none of `settledRaces`'s
    /// caching — used directly by `todaysRaces` to pull in today's
    /// already-run races, since today can never be safely cached
    /// permanently (more races finish, and existing ones can still be
    /// field-filled, as the day goes).
    private func settledRacesUncached(onDay date: Date) async throws -> [Race] {
        let key = Self.resultsDateFormatter.string(from: date)
        // Lossy: one unreadable race must not lose the whole day. Today's
        // list merges these quietly, so a single odd race used to make every
        // meeting that had finished racing vanish from the Races tab.
        // Paged: a day across several countries can pass 200 races (2
        // credits a page); capped so a feed fault can't loop on credits.
        var results: [PEResultRace] = []
        for page in 0..<Self.maximumResultPages {
            let rows = try await get(
                path: "/v1/racing/results",
                query: ["categories": "horse", "country": countryQuery, "date": key,
                        "limit": String(Self.resultsPageSize), "offset": String(page * Self.resultsPageSize)],
                as: LossyArray<PEResultRace>.self
            )
            results += rows.elements
            if rows.rowCount < Self.resultsPageSize { break }
        }
        // Unlike `todaysRaces`, this trusts the server's own `date`
        // filtering completely — matching it defensively here as well
        // costs nothing and removes the one asymmetry between the two
        // paths, in case a race ever comes back tagged to the wrong day.
        let targetDay = AUCalendar.startOfDay(for: date)
        return results
            .map { PuntersEdgeMapper.settledRace(from: $0) }
            .filter { AUCalendar.startOfDay(for: $0.startTime) == targetDay }
    }

    /// The most `/results` returns per page.
    static let resultsPageSize = 200
    /// Pages read at most per day (600 races; AU alone is about 90).
    static let maximumResultPages = 3

    /// The chosen countries as the `country` query value, e.g. "AU,GB".
    var countryQuery: String {
        RacingCountry.queryValue(for: countries())
    }

    /// The results cache key for a day: the date alone for Australia only
    /// (so days cached before countries existed are still used), else the
    /// date plus the countries, e.g. "2026-11-07-AU-GB".
    private func cacheKey(forDay date: Date) -> String {
        let day = Self.resultsDateFormatter.string(from: date)
        let chosen = countries()
        guard chosen != [.australia] else { return day }
        return "\(day)-\(RacingCountry.queryValue(for: chosen).replacingOccurrences(of: ",", with: "-"))"
    }

    /// `yyyy-MM-dd` in Sydney time, the day format every endpoint takes.
    static let resultsDateFormatter = AUCalendar.dayFormatter("yyyy-MM-dd")

    /// No meetingId exists on this API — group by venue + local race
    /// date, which is what "one meeting" means in AU racing terms.
    /// `PuntersEdgeMapper.meetingKey` computes this identically for
    /// `Race.meetingId`, so the two never drift apart.
    private func group(_ races: [Race]) -> [Meeting] {
        let grouped = Dictionary(grouping: races, by: \.meetingId)
        var meetings: [Meeting] = []
        for (key, races) in grouped {
            guard let first = races.first else { continue }
            meetings.append(Meeting(
                id: key,
                track: first.track,
                state: nil,
                country: races.compactMap(\.racingCountry).first?.rawValue ?? first.country ?? RacingCountry.australia.rawValue,
                date: first.startTime,
                races: races.sorted { $0.raceNumber < $1.raceNumber }
            ))
        }
        return meetings.sorted { $0.track < $1.track }
    }

    /// Authenticated GET that decodes JSON and records the credits-remaining
    /// header. Every PuntersEdge request goes through here, so this is where
    /// the daily limit is enforced. Internal so the `PuntersEdgeClient+…`
    /// files share it.
    func get<Result: Decodable>(path: String, query: [String: String], as type: Result.Type = Result.self) async throws -> Result {
        guard let apiKey = apiKey(), !apiKey.isEmpty else {
            throw NetworkError.missingCredentials(provider: "PuntersEdge")
        }
        // The address is built before counting, so one that can't be built
        // fails without using up the daily limit.
        guard var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw NetworkError.invalidResponse
        }
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw NetworkError.invalidResponse }

        // Security: spending limit (owner standard §3); throws before sending.
        try usageMeter.spend(PuntersEdgeCredits.cost(ofPath: path), now: now())

        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw NetworkError.invalidResponse }
        // Every response carries this, per PuntersEdge — capturing it
        // costs nothing extra and lets Settings show the free-tier
        // balance without spending a call just to check it.
        if let remaining = http.value(forHTTPHeaderField: "X-Credits-Remaining").flatMap(Int.init) {
            recordCreditsRemaining(remaining)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw NetworkError.httpStatus(http.statusCode, body: String(data: data, encoding: .utf8))
        }

        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            return try decoder.decode(Result.self, from: data)
        } catch {
            throw NetworkError.decoding(underlying: error)
        }
    }
}
