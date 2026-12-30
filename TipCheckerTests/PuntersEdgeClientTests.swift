// PuntersEdgeClientTests.swift
// TipCheckerTests
//
// PuntersEdgeClient against made-up responses shaped like the live feed (Fixtures/puntersedge-*.json):
// decoding quirks, today vs settled days, caching, prices and errors. The
// race card and form are in PuntersEdgeCardTests. No network, Keychain,
// real cache or saved preferences.

import Foundation
import Testing
@testable import TipChecker

/// Offline tests for `PuntersEdgeClient`.
struct PuntersEdgeClientTests {
    /// Sydney noon on 2026-10-23, the day the samples were captured.
    private let captureDay = Date(timeIntervalSince1970: 1_792_717_200)
    /// The settled day in the results sample (2026-10-22, Sydney).
    private var resultsDay: Date { captureDay.addingTimeInterval(-86_400) }

    /// Serves the fixtures by endpoint; `/results` only has data for 2026-10-22.
    private func makeClient(
        recorder: RequestRecorder = RequestRecorder(),
        cacheFolder: URL = FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)"),
        credits: CreditsBox = CreditsBox(),
        apiKey: String? = "TEST-KEY",
        status: Int = 200,
        usage: UsageBox = UsageBox(),
        eventsData: Data? = nil
    ) -> PuntersEdgeClient {
        let session = StubURLProtocol.makeSession { request in
            recorder.append(request)
            guard status == 200 else {
                return StubURLProtocol.respond(to: request, status: status, data: Data(#"{"detail":"bad request"}"#.utf8))
            }
            let path = request.url?.path ?? ""
            let date = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "date" }?.value
            let data: Data
            if path.hasSuffix("/events") {
                data = try eventsData ?? Fixture.data("puntersedge-events")
            } else if path.hasSuffix("/best-odds") {
                data = try Fixture.data("puntersedge-best-odds")
            } else if date == "2026-10-22" {
                data = try Fixture.data("puntersedge-results")
            } else {
                data = Data("[]".utf8)
            }
            return StubURLProtocol.respond(to: request, data: data, headers: ["X-Credits-Remaining": "2963"])
        }
        let now = captureDay
        return PuntersEdgeClient(
            session: session,
            diskCache: ResultsDiskCache(directory: cacheFolder),
            apiKey: { apiKey },
            recordCreditsRemaining: { credits.set($0) },
            usageMeter: usage.meter,
            now: { now }
        )
    }

    @Test func todaysMeetingsAreGroupedAndDecodeTheFeedsQuirks() async throws {
        let meetings = try await makeClient().meetings(on: captureDay)

        #expect(meetings.map(\.track) == ["Albion Park", "Ballarat", "Canberra"]) // sorted by track
        let ballarat = try #require(meetings.first { $0.track == "Ballarat" })
        #expect(ballarat.races.map(\.raceNumber) == [1, 2])
        let race1 = ballarat.races[0]
        #expect(race1.distanceMetres == 1000)
        #expect(race1.raceType == .setWeights)
        // Barrier arrives as the string "4" — decoded leniently.
        #expect(race1.runners.first { $0.number == 6 }?.barrier == 4)
        #expect(race1.runners.allSatisfy { $0.scratched })

        let albion = try #require(meetings.first { $0.track == "Albion Park" }?.races.first)
        #expect(albion.name == "R1")          // race_name was null
        #expect(albion.distanceMetres == 0)   // distance_m was null
        #expect(meetings.first { $0.track == "Canberra" }?.races.first?.raceType == .handicap)
    }

    @Test func pastDayReturnsSettledRacesWithResultsAndStartingPrices() async throws {
        let races = try await makeClient().meetings(on: resultsDay).flatMap(\.races)

        let geraldton7 = try #require(races.first { $0.track == "Geraldton" && $0.raceNumber == 7 })
        #expect(geraldton7.isSettled)
        // "Race R Sprint" says nothing about conditions.
        #expect(geraldton7.raceType == .unclassified)
        #expect(races.first { $0.name.hasSuffix("Handicap") }?.raceType == .handicap)
        #expect(geraldton7.fieldSize == 11)
        let winner = try #require(geraldton7.runners.first { $0.finishingPosition == 1 })
        #expect(winner.name == "Eager Pebble")
        #expect(winner.barrier == 9)                 // "box" in this endpoint
        #expect(winner.market?.winOdds == 3.3)       // starting price
        #expect(geraldton7.runners.first { $0.number == 3 }?.scratched == true)

        // race_id null → id built from venue, race number and date.
        #expect(races.contains { $0.id == "geraldton-r6-2026-10-22" })
        // runners null and no placings yet → an empty, unsettled race.
        let ipswich = try #require(races.first { $0.track == "Ipswich" })
        #expect(ipswich.runners.isEmpty)
        #expect(!ipswich.isSettled)
    }

    @Test func aSettledDayIsFetchedOnceThenServedFromMemoryAndDisk() async throws {
        let recorder = RequestRecorder()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }

        let client = makeClient(recorder: recorder, cacheFolder: folder)
        _ = try await client.meetings(on: resultsDay)
        _ = try await client.meetings(on: resultsDay)
        // A new client (a new app launch) reads the disk cache.
        _ = try await makeClient(recorder: recorder, cacheFolder: folder).meetings(on: resultsDay)

        #expect(recorder.requests.count == 1)
    }

    @Test func bestOddsGivePricesMatchedByRaceIdFromOnePull() async throws {
        let recorder = RequestRecorder()
        let client = makeClient(recorder: recorder)
        let races = try await client.meetings(on: captureDay).flatMap(\.races)
        let race = try #require(races.first { $0.raceNumber == 1 && $0.track == "Ballarat" })

        let prices = try await client.marketPrices(for: race)
        #expect(prices[11]?.winOdds == 4.4)
        #expect(prices[11]?.placeOdds == 1.76)
        #expect(prices.values.allSatisfy { $0.source == .puntersEdge })

        // A second race within 5 minutes reuses the same pull: 3 credits, not 6.
        _ = try await client.marketPrices(for: races[1])
        let pulls = recorder.requests.filter { $0.url?.path.hasSuffix("/best-odds") == true }
        #expect(pulls.count == 1)
        #expect(query(pulls.first)["hours_ahead"] == "24")
    }

    @Test func aRunnerWithNoStatusIsNotTreatedAsScratched() async throws {
        let payload = #"""
        [{"race_id":"r1","venue":"Randwick","venue_id":"randwick","race_number":1,"race_name":"Test Handicap",
          "distance_m":1200,"start_time":"2026-10-22T03:00:00Z","placings":[],"deductions":[],
          "runners":[{"name":"A","number":1,"position":1,"sp":3.0,"status":null},
                     {"name":"B","number":2,"position":null,"sp":null,"status":"Scratched"},
                     {"name":"C","number":3,"position":2,"sp":4.0,"status":"ran"}]}]
        """#
        let session = StubURLProtocol.makeSession { request in
            StubURLProtocol.respond(to: request, data: Data(payload.utf8))
        }
        let now = captureDay
        let client = PuntersEdgeClient(session: session,
                                       diskCache: ResultsDiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)")),
                                       apiKey: { "TEST-KEY" }, recordCreditsRemaining: { _ in },
                                       usageMeter: UsageBox().meter, now: { now })
        let race = try #require(try await client.meetings(on: resultsDay).first?.races.first)
        #expect(race.runners.filter(\.scratched).map(\.number) == [2])
        #expect(race.fieldSize == 2)
    }

    @Test func eachResponseRecordsTheCreditsRemaining() async throws {
        let credits = CreditsBox()
        _ = try await makeClient(credits: credits).meetings(on: resultsDay)
        #expect(credits.value == 2963)
    }

    @Test func missingKeyThrowsWithoutCallingTheNetwork() async {
        let recorder = RequestRecorder()
        let client = makeClient(recorder: recorder, apiKey: nil)
        await #expect(throws: NetworkError.self) { try await client.meetings(on: resultsDay) }
        #expect(recorder.requests.isEmpty)
    }

    @Test func rejectedRequestKeepsTheBodyOnlyInDetails() async {
        do {
            _ = try await makeClient(status: 422).meetings(on: resultsDay)
            Issue.record("Expected an HTTP error")
        } catch let error as NetworkError {
            #expect(error.technicalDetails?.contains("bad request") == true)
            #expect(error.errorDescription?.contains("bad request") == false)
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    // MARK: - Which day asks what

    private func query(_ request: URLRequest?) -> [String: String] {
        let items = request?.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    }

    private func eventsRequest(in recorder: RequestRecorder) -> URLRequest? {
        recorder.requests.first { $0.url?.path.hasSuffix("/events") == true }
    }

    @Test func todayIsAskedForByDateIncludingUnconfirmedMeetings() async throws {
        let recorder = RequestRecorder()
        _ = try await makeClient(recorder: recorder).meetings(on: captureDay)
        let sent = query(eventsRequest(in: recorder))
        #expect(sent["date"] == "2026-10-23")
        #expect(sent["include_unresolved"] == "true")
        #expect(sent["country"] == "AU")
        #expect(sent["hours_ahead"] == nil)
    }

    @Test func aDayBeyondTheCardIsRefusedWithoutSpendingACredit() async {
        let recorder = RequestRecorder()
        let tooFar = captureDay.addingTimeInterval(TimeInterval(PuntersEdgeClient.maximumDaysAhead + 1) * 86_400)
        await #expect(throws: NetworkError.self) { try await makeClient(recorder: recorder).meetings(on: tooFar) }
        #expect(recorder.requests.isEmpty)
    }

    @Test func aRaceWithNoCountryOrVenueCodeIsKeptAndAnUnreadableOneIsSkipped() async throws {
        let original = try Fixture.data("puntersedge-events")
        var races = try #require(try JSONSerialization.jsonObject(with: original) as? [[String: Any]])
        races[0]["country"] = NSNull()
        // The spec allows a null venue_id; the race must stay in its meeting.
        let ballarat = try #require(races.firstIndex { $0["venue"] as? String == "Ballarat" })
        races[ballarat]["venue_id"] = NSNull()
        let payload: [Any] = races + [["race_id": "broken"], NSNull()]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let meetings = try await makeClient(eventsData: data).meetings(on: captureDay)
        #expect(meetings.map(\.track) == ["Albion Park", "Ballarat", "Canberra"])
        #expect(meetings.first { $0.track == "Ballarat" }?.races.map(\.raceNumber) == [1, 2])
    }

    @Test func oneUnreadableResultDoesNotLoseTheRestOfTheDay() async throws {
        let original = try Fixture.data("puntersedge-results")
        var results = try #require(try JSONSerialization.jsonObject(with: original) as? [[String: Any]])
        let expected = results.count
        results[0]["venue_id"] = NSNull()
        let payload = try JSONSerialization.data(withJSONObject: results + [["venue": "Broken"]])
        let session = StubURLProtocol.makeSession { request in
            StubURLProtocol.respond(to: request, data: payload)
        }
        let now = captureDay
        let client = PuntersEdgeClient(session: session,
                                       diskCache: ResultsDiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)")),
                                       apiKey: { "TEST-KEY" }, recordCreditsRemaining: { _ in },
                                       usageMeter: UsageBox().meter, now: { now })
        let races = try await client.meetings(on: resultsDay).flatMap(\.races)
        #expect(races.count == expected)
    }
}

/// Thread-safe holder for the credits count a client reports.
final class CreditsBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Int?

    /// The last value reported, if any.
    var value: Int? { lock.withLock { stored } }

    /// - Parameter value: Credits remaining from a response header.
    func set(_ value: Int) { lock.withLock { stored = value } }
}
