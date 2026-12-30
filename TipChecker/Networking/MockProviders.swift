// MockProviders.swift
// TipChecker · Networking
//
// Fixed sample data and mock providers used when no real credentials
// are set, and in SwiftUI previews. Every person, horse and race name is made up.

import Foundation

/// In-memory fixture data so Views, previews, and the Simulator can run
/// end-to-end before any real API key is configured. Not used when real
/// credentials are present — `AppEnvironment` decides which to inject.
enum MockProviders {
    /// One Randwick meeting with a single four-runner race, fully priced and with form.
    static let sampleMeeting: Meeting = {
        let raceId = "mock-race-1"

        let fastLaneStats = CareerStats(starts: 18, wins: 6, seconds: 4, thirds: 2)
        let fastLaneForm = FormRecord(careerStats: fastLaneStats, pastRuns: samplePastRuns(positions: [1, 2, 1, 4, 3]))
        let fastLaneMarket = MarketPrice(source: .puntersEdge, winOdds: 3.4, placeOdds: 1.6, lastUpdated: .now)
        let fastLane = Runner(id: "\(raceId)-1", raceId: raceId, number: 1, name: "Fast Lane", barrier: 4, jockey: "A. Ashdown", trainer: "P. Pemberwick", scratched: false, market: fastLaneMarket, form: fastLaneForm)

        let betterValueStats = CareerStats(starts: 12, wins: 5, seconds: 3, thirds: 1)
        let betterValueForm = FormRecord(careerStats: betterValueStats, pastRuns: samplePastRuns(positions: [1, 1, 2, 1, 6]))
        let betterValueMarket = MarketPrice(source: .puntersEdge, winOdds: 4.8, placeOdds: 1.9, lastUpdated: .now)
        let betterValue = Runner(id: "\(raceId)-2", raceId: raceId, number: 2, name: "Better Value", barrier: 1, jockey: "R. Rookwell", trainer: "M. Marlowby", scratched: false, market: betterValueMarket, form: betterValueForm)

        let marketMoverStats = CareerStats(starts: 9, wins: 2, seconds: 2, thirds: 3)
        let marketMoverForm = FormRecord(careerStats: marketMoverStats, pastRuns: samplePastRuns(positions: [4, 3, 5, 2, 3]))
        let marketMoverMarket = MarketPrice(source: .puntersEdge, winOdds: 6.5, placeOdds: 2.4, lastUpdated: .now)
        let marketMover = Runner(id: "\(raceId)-3", raceId: raceId, number: 3, name: "Market Mover", barrier: 7, jockey: "L. Larkmoor", trainer: "D. Dunthorpe", scratched: false, market: marketMoverMarket, form: marketMoverForm)

        let longshotStats = CareerStats(starts: 22, wins: 1, seconds: 3, thirds: 2)
        let longshotForm = FormRecord(careerStats: longshotStats, pastRuns: samplePastRuns(positions: [7, 8, 6, 9, 5]))
        let longshotMarket = MarketPrice(source: .puntersEdge, winOdds: 15.0, placeOdds: 4.5, lastUpdated: .now)
        let longshot = Runner(id: "\(raceId)-4", raceId: raceId, number: 4, name: "Longshot Larry", barrier: 9, jockey: "S. Stonefold", trainer: "F. Fennimore", scratched: false, market: longshotMarket, form: longshotForm)

        let runners = [fastLane, betterValue, marketMover, longshot]

        let race = Race(
            id: raceId,
            meetingId: "mock-meeting-1",
            track: "Randwick",
            raceNumber: 7,
            name: "Sample Sprint",
            raceType: .weightForAge,
            grade: .group1,
            distanceMetres: 1200,
            startTime: .now.addingTimeInterval(3600),
            runners: runners
        )

        return Meeting(id: "mock-meeting-1", track: "Randwick", state: "NSW", country: "AU", date: .now, races: [race])
    }()

    private static func samplePastRuns(positions: [Int]) -> [PastRun] {
        positions.enumerated().map { index, position in
            PastRun(
                date: Date().addingTimeInterval(TimeInterval(-(index + 1) * 21 * 86400)),
                raceName: "Sample Race \(index + 1)",
                raceClass: "Group 2",
                distanceMetres: 1200,
                trackCondition: "Good 4",
                position: position,
                starters: 10,
                margin: Double(position - 1) * 0.5,
                weight: 57.5,
                barrier: index + 1,
                jockey: "Sample Jockey",
                startingPrice: 4.0,
                trackName: "Randwick"
            )
        }
    }
}

/// Returns `MockProviders.sampleMeeting` for every date, and each race's own runners as its field.
struct MockRaceCalendarProvider: RaceCalendarProviding, RaceFieldProviding {
    /// Always the sample meeting, whatever the date.
    func meetings(on date: Date) async throws -> [Meeting] {
        [MockProviders.sampleMeeting]
    }

    /// The race's existing runners.
    func fieldRunners(for race: Race) async throws -> [Runner] {
        race.runners
    }
}

/// Returns the prices already attached to the race's runners.
struct MockMarketOddsProvider: MarketOddsProviding {
    /// Prices taken from each runner's `market`.
    func marketPrices(for race: Race) async throws -> [Int: MarketPrice] {
        Dictionary(uniqueKeysWithValues: race.runners.compactMap { runner in
            runner.market.map { (runner.number, $0) }
        })
    }
}

/// Returns the form already attached to the race's runners.
struct MockFormDataProvider: FormDataProviding {
    /// Form taken from each runner's `form`.
    func formRecords(for race: Race) async throws -> [Int: FormRecord] {
        Dictionary(uniqueKeysWithValues: race.runners.compactMap { runner in
            runner.form.map { (runner.number, $0) }
        })
    }
}
