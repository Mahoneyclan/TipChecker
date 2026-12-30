// PuntersEdgeCardTests.swift
// TipCheckerTests
//
// PuntersEdgeClient's race card, odds and form against made-up responses shaped
// like the live feed (Fixtures/puntersedge-acceptances.json, -form.json,
// -best-odds-day.json), plus matching venues and tips across feeds.

import Foundation
import Testing
@testable import TipChecker

/// Offline tests for the acceptance card, the odds pull, field form and `VenueName`.
struct PuntersEdgeCardTests {
    /// Sydney noon on 2026-11-02, when the samples were captured; the card is for the 3rd.
    private let captureDay = Date(timeIntervalSince1970: 1_793_581_200)
    private var cardDay: Date { captureDay.addingTimeInterval(86_400) }

    private func makeClient(recorder: RequestRecorder = RequestRecorder()) -> PuntersEdgeClient {
        let session = StubURLProtocol.makeSession { request in
            recorder.append(request)
            let path = request.url?.path ?? ""
            let data: Data
            if path.hasSuffix("/acceptances") {
                data = try Fixture.data("puntersedge-acceptances")
            } else if path.hasSuffix("/form") {
                data = try Fixture.data("puntersedge-form")
            } else if path.hasSuffix("/best-odds") {
                data = try Fixture.data("puntersedge-best-odds-day")
            } else {
                data = Data("[]".utf8)
            }
            return StubURLProtocol.respond(to: request, data: data)
        }
        let now = captureDay
        return PuntersEdgeClient(
            session: session,
            diskCache: ResultsDiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)")),
            apiKey: { "TEST-KEY" }, recordCreditsRemaining: { _ in },
            usageMeter: UsageBox().meter, now: { now }
        )
    }

    private func requests(to endpoint: String, in recorder: RequestRecorder) -> [URLRequest] {
        recorder.requests.filter { $0.url?.path.hasSuffix(endpoint) == true }
    }

    // MARK: - The card

    @Test func tomorrowComesFromTheCardWithFullFieldsAndNoEmergencies() async throws {
        let recorder = RequestRecorder()
        let client = makeClient(recorder: recorder)
        let meetings = try await client.meetings(on: cardDay)

        #expect(meetings.map(\.track) == ["Ascot", "Royal Randwick"])
        let randwick = try #require(meetings.first { $0.track == "Royal Randwick" })
        let race2 = try #require(randwick.races.first { $0.raceNumber == 2 })
        #expect(race2.runners.count == 17)                                  // 20 accepted, 3 emergencies left out
        #expect(race2.runners.filter(\.scratched).map(\.number) == [2, 11, 13])
        #expect(race2.distanceMetres == 1000)
        #expect(race2.raceType == .handicap)
        #expect(race2.id == "royal-randwick-r2-2026-11-03")                // no PuntersEdge id yet
        let race1 = try #require(randwick.races.first)
        #expect(race1.startTime == ISO8601DateFormatter().date(from: "2026-11-03T00:45:00Z")) // 11:45AM Sydney
        #expect(race1.runners.first?.name == "Amber Acorn")
        #expect(race1.runners.first?.barrier == 5)
        #expect(race1.runners.first?.jockey == "Alex Ashdown")

        _ = try await client.meetings(on: cardDay) // within 30 minutes: no new request
        let sent = requests(to: "/acceptances", in: recorder)
        #expect(sent.count == 1)
        #expect(sent.first?.url?.query?.contains("date=2026-11-03") == true)
    }

    @Test func aRaceOnTheLiveFeedGetsItsFieldFromTheCardDespiteTheOfficialVenueName() async throws {
        let live = TestData.race(id: "live-id", track: "Randwick", number: 2, date: cardDay, runners: [])
        let field = try await makeClient().fieldRunners(for: live)
        #expect(field.count == 17)
        #expect(field.allSatisfy { $0.raceId == "live-id" })
        #expect(field.first { $0.number == 11 }?.scratched == true)
    }

    // MARK: - Odds

    @Test func oddsMatchByIdOrForACardRaceByVenueNumberAndDay() async throws {
        let recorder = RequestRecorder()
        let client = makeClient(recorder: recorder)
        let byId = TestData.race(id: "5695ad17-5a6f-5926-9f9f-0263f4c89e05", track: "Ballarat", number: 1, date: captureDay, runners: [])
        let prices = try await client.marketPrices(for: byId)
        #expect(prices[1]?.winOdds == 2.53)
        #expect(prices[1]?.placeOdds == 1.29)

        let fromCard = TestData.race(id: "ballarat-r2-2026-11-02", track: "Ballarat", number: 2, date: captureDay, runners: [])
        #expect(try await client.marketPrices(for: fromCard)[1]?.winOdds == 1.71)
        let otherDay = TestData.race(id: "x", track: "Ballarat", number: 2, date: cardDay, runners: [])
        #expect(try await client.marketPrices(for: otherDay).isEmpty)
        #expect(requests(to: "/best-odds", in: recorder).count == 1) // one pull shared
    }

    // MARK: - Form

    @Test func formComesFromOneCallForTheWholeField() async throws {
        let recorder = RequestRecorder()
        let client = makeClient(recorder: recorder)
        let race = TestData.race(id: "aquis-park-gold-coast-poly-r1-2026-11-03", track: "Aquis Park Gold Coast Poly",
                                 number: 1, date: cardDay, runners: [])
        let form = try await client.formRecords(for: race)

        let runner3 = try #require(form[3])
        #expect(runner3.careerStats.starts == 5)
        #expect(runner3.careerStats.placeStrikeRate == 0.4)    // 2 top-three finishes in 5
        #expect(runner3.pastRuns.count == 3)
        #expect(runner3.pastRuns.first?.position == 3)          // newest first
        #expect(runner3.pastRuns.first?.startingPrice == 16.5)
        #expect(runner3.pastRuns.first?.margin == 2.84)
        #expect(runner3.pastRuns.first?.trackName == "Gold Coast Poly")
        #expect(form[4] == nil)                              // scratched every time: no runs

        _ = try await client.formRecords(for: race)          // cached for the launch
        let sent = requests(to: "/form", in: recorder)
        #expect(sent.count == 1)
        let query = sent.first?.url?.query ?? ""
        #expect(query.contains("race_number=1") && query.contains("meeting_date=2026-11-03"))
        #expect(!query.contains("race_id"))                  // no PuntersEdge id to send yet
    }

    // MARK: - Venues and tips across feeds

    @Test(arguments: [
        ("Randwick", "Royal Randwick", true),
        ("Bundaberg", "Sportsbet Bundaberg", true),
        ("Gold Coast Poly", "Aquis Park Gold Coast Poly", true),
        ("Mansfield", "Mansfield,Picnic", true),
        ("Randwick", "Warwick Farm", false),
        ("", "Randwick", false),
    ])
    func venueNamesMatchWhenOneHoldsEveryWordOfTheOther(lhs: String, rhs: String, same: Bool) {
        #expect(VenueName.same(lhs, rhs) == same)
    }

    @Test func anExactVenueBeatsALongerOneThatAlsoMatches() {
        #expect(VenueName.best(for: "Sunshine Coast", in: ["Sunshine Coast Poly Track", "Sunshine Coast"], name: { $0 }) == "Sunshine Coast")
    }

    @Test func aTipLoggedFromTheCardIsFoundOnRaceDayAndInTheResults() {
        let tip = TipRecord(
            raceId: "royal-randwick-r2-2026-11-03", raceName: "R2", track: "Royal Randwick", raceDate: cardDay,
            bucketIdentifier: "b", friendTipRunnerNumber: 1, friendTipRunnerName: "Pratt", marketRankAtTip: nil, formRankAtTip: nil
        )
        tip.raceNumber = 2
        let liveScratchingsOnly = TestData.race(id: "uuid", track: "Randwick", number: 2, date: cardDay,
                                                runners: [TestData.runner(11, name: "Someone Else", scratched: true)])
        let settled = TestData.race(id: "other", track: "Randwick", number: 2, date: cardDay,
                                    runners: [TestData.runner(1, name: "Pratt", position: 1)])
        let anotherRace = TestData.race(id: "r3", track: "Randwick", number: 3, date: cardDay, runners: [])
        #expect(tip.isLogged(for: liveScratchingsOnly))
        #expect(tip.isLogged(for: settled))
        #expect(!tip.isLogged(for: anotherRace))
    }
}
