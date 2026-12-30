// CountriesTests.swift
// TipCheckerTests
//
// Racing outside Australia: what the Races tab shows, what PuntersEdge is
// asked for, same-named courses kept apart, safe tip matching, and no form
// look-up for overseas races. No network, Keychain or saved preferences.

import Foundation
import Testing
@testable import TipChecker

/// Tests for the countries setting and everything it changes.
struct CountriesTests {
    /// Sydney noon on 2026-10-23; the past day used is 2026-10-22.
    private let now = Date(timeIntervalSince1970: 1_792_717_200)
    private var pastDay: Date { now.addingTimeInterval(-86_400) }

    private func meeting(_ track: String, country: String) -> Meeting {
        Meeting(id: "\(country)-\(track)", track: track, state: nil, country: country, date: now, races: [])
    }

    // MARK: - Races tab

    @Test func trackChoicesLimitAustraliaOnlyAndUnchosenCountriesAreHidden() {
        let meetings = [
            meeting("Randwick", country: "AU"), meeting("Hawkesbury", country: "AU"),
            meeting("Ascot", country: "GB"), meeting("Kelso", country: "GB"), meeting("Del Mar", country: "US"),
        ]
        let groups = RaceListFilter.groups(meetings, countries: [.australia, .greatBritain], trackWhitelist: ["Randwick"])

        #expect(groups.map(\.country) == [.australia, .greatBritain])
        #expect(groups[0].meetings.map(\.track) == ["Randwick"])
        #expect(groups[1].meetings.map(\.track) == ["Ascot", "Kelso"])

        // "All" in Settings › Tracks: every Australian course, whatever the list.
        let all = RaceListFilter.groups(meetings, countries: [.australia], trackWhitelist: ["Randwick"], showAllTracks: true)
        #expect(all.first?.meetings.map(\.track) == ["Randwick", "Hawkesbury"])
    }

    @Test func theTracksSummaryNamesChosenTracksNotRacingAndHiddenCoursesThatAre() {
        let meetings = [meeting("Royal Randwick", country: "AU"), meeting("Hawkesbury", country: "AU"), meeting("Ascot", country: "GB")]
        let chosen: Set<String> = ["Randwick", "Caulfield", "Flemington"]
        #expect(RaceListFilter.notRacing(meetings, trackWhitelist: chosen) == ["Flemington", "Caulfield"]) // Settings order
        #expect(RaceListFilter.alsoRacing(meetings, trackWhitelist: chosen) == ["Hawkesbury"])               // GB Ascot isn't Australian
    }

    @Test func nextToStartIsTheSoonestRacesNotYetRun() {
        let soon = TestData.race(id: "soon", number: 2, date: now.addingTimeInterval(600), runners: [])
        let later = TestData.race(id: "later", number: 3, date: now.addingTimeInterval(3_600), runners: [])
        let latest = TestData.race(id: "latest", number: 4, date: now.addingTimeInterval(7_200), runners: [])
        let gone = TestData.race(id: "gone", number: 1, date: now.addingTimeInterval(-600), runners: [])
        let run = TestData.race(id: "run", number: 5, date: now.addingTimeInterval(300), runners: [TestData.runner(1, position: 1)])
        var course = meeting("Randwick", country: "AU")
        course.races = [latest, gone, later, run, soon]
        let groups = [RaceListFilter.CountryGroup(country: .australia, meetings: [course])]
        #expect(RaceListFilter.nextToStart(in: groups, now: now).map(\.id) == ["soon", "later"])
    }

    @Test(arguments: [(30, "in 1 min"), (-60, "starting now"), (665, "in 12 min"), (3_600, "in 1 hr"), (3_900, "in 1 hr 5 min")] as [(Double, String)])
    func countdownsReadPlainly(seconds: Double, expected: String) {
        #expect(StartTime.countdown(to: now.addingTimeInterval(seconds), now: now) == expected)
    }

    // MARK: - What PuntersEdge is asked for

    private func client(countries: Set<RacingCountry>, recorder: RequestRecorder, results: @escaping @Sendable (Int) -> Data) -> PuntersEdgeClient {
        let session = StubURLProtocol.makeSession { request in
            recorder.append(request)
            let offset = Int(Self.query(request)["offset"] ?? "0") ?? 0
            return StubURLProtocol.respond(to: request, data: results(offset))
        }
        let now = now
        return PuntersEdgeClient(
            session: session,
            diskCache: ResultsDiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)")),
            apiKey: { "TEST-KEY" }, recordCreditsRemaining: { _ in }, usageMeter: UsageBox().meter,
            countries: { countries }, now: { now }
        )
    }

    private static func query(_ request: URLRequest) -> [String: String] {
        let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    }

    /// One settled race on 2026-10-22 as `/results` sends it.
    private static func result(id: String, venue: String, number: Int, country: String) -> [String: Any] {
        ["race_id": id, "venue": venue, "venue_id": venue.lowercased(), "race_number": number,
         "start_time": "2026-10-22T03:00:00Z", "country": country,
         "placings": [["name": "Winner \(id)", "number": 1, "position": 1, "sp": 3.0]]]
    }

    @Test func aBusyPastDayIsPagedAndSameNamedCoursesStayApart() async throws {
        let recorder = RequestRecorder()
        let fullPage = try JSONSerialization.data(withJSONObject: (1...200).map {
            Self.result(id: "fill-\($0)", venue: "Flemington", number: $0, country: "AU")
        })
        let lastPage = try JSONSerialization.data(withJSONObject: [
            Self.result(id: "au-ascot", venue: "Ascot", number: 1, country: "AU"),
            Self.result(id: "gb-ascot", venue: "Ascot", number: 1, country: "GB"),
        ])
        let client = client(countries: [.greatBritain, .australia], recorder: recorder) { $0 == 0 ? fullPage : lastPage }

        let meetings = try await client.meetings(on: pastDay)

        let sent = recorder.requests.map(Self.query)
        #expect(sent.map { $0["offset"] } == ["0", "200"])
        #expect(sent.allSatisfy { $0["country"] == "AU,GB" })
        let ascots = meetings.filter { $0.track == "Ascot" }
        #expect(Set(ascots.map(\.country)) == ["AU", "GB"])
        #expect(ascots.allSatisfy { $0.races.count == 1 })
    }

    @Test func daysAheadWithoutAustraliaAreEmptyAndSpendNothing() async throws {
        let recorder = RequestRecorder()
        let client = client(countries: [.newZealand], recorder: recorder) { _ in Data("[]".utf8) }
        let meetings = try await client.meetings(on: now.addingTimeInterval(86_400))
        #expect(meetings.isEmpty)
        #expect(recorder.requests.isEmpty)
    }

    // MARK: - Matching a tip to its race

    private func tip(track: String, number: Int, horse: String = "Not Racing Today") -> TipRecord {
        let record = TipRecord(
            raceId: "card-id", raceName: "R\(number)", track: track, raceDate: TestData.raceDay,
            bucketIdentifier: "b", friendTipRunnerNumber: 1, friendTipRunnerName: horse,
            marketRankAtTip: nil, formRankAtTip: nil
        )
        record.raceNumber = number
        return record
    }

    @Test func aCourseNameRacingTwiceIsLeftUnmatchedButTheHorseOrIdStillMatch() {
        let perth = TestData.race(id: "perth", track: "Ascot", number: 3, runners: [TestData.runner(1, name: "Swift Lass")])
        var england = TestData.race(id: "england", track: "Ascot", number: 3, runners: [TestData.runner(1, name: "Royal Mile")])
        england.country = "GB"

        #expect(tip(track: "Ascot", number: 3).bestMatch(in: [england, perth]) == nil)
        #expect(tip(track: "Ascot", number: 3, horse: "Swift Lass").bestMatch(in: [england, perth])?.id == "perth")
        #expect(tip(track: "Ascot", number: 3).bestMatch(in: [perth])?.id == "perth")
        let byId = tip(track: "Ascot", number: 3)
        byId.raceId = "england"
        #expect(byId.bestMatch(in: [perth, england])?.id == "england")
    }

    // MARK: - Race Detail

    @MainActor
    @Test func anOverseasRaceSkipsTheFormLookUpAndSaysWhy() async {
        var race = MockProviders.sampleMeeting.races[0]
        race.country = "GB"
        let viewModel = RaceDetailViewModel(race: race)
        let form = FormCallCounter()
        let container = PersistenceController.makeInMemoryContainer()

        await viewModel.load(marketProvider: MockMarketOddsProvider(), formProvider: form,
                             fieldProvider: MockRaceCalendarProvider(), modelContext: container.mainContext)

        #expect(form.calls == 0)
        #expect(viewModel.formScores.isEmpty)
        #expect(!viewModel.marketScores.isEmpty)
        #expect(viewModel.providerWarnings.map(\.message) == [RaceDetailViewModel.formIsAustralianOnly])
    }
}

/// Counts form look-ups and returns none.
private final class FormCallCounter: FormDataProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var calls: Int { lock.withLock { count } }

    func formRecords(for race: Race) async throws -> [Int: FormRecord] {
        lock.withLock { count += 1 }
        return [:]
    }
}
