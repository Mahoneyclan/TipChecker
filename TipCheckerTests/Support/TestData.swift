// TestData.swift
// TipCheckerTests · Support
//
// Builders for races, runners and form used across tests, plus a fake
// calendar provider.

import Foundation
@testable import TipChecker

/// Small factories so tests state only what matters to them.
enum TestData {
    /// A fixed Sydney-afternoon instant (2026-10-20 15:00 AEDT) for stable dates.
    static let raceDay = Date(timeIntervalSince1970: 1_792_468_800)

    /// - Returns: A runner with optional price, form and result.
    static func runner(
        _ number: Int,
        name: String? = nil,
        raceId: String = "race",
        odds: Double? = nil,
        form: FormRecord? = nil,
        position: Int? = nil,
        jockey: String? = nil,
        scratched: Bool = false
    ) -> Runner {
        Runner(
            id: "\(raceId)-\(number)",
            raceId: raceId,
            number: number,
            name: name ?? "Runner \(number)",
            barrier: nil,
            jockey: jockey,
            trainer: nil,
            scratched: scratched,
            market: odds.map { MarketPrice(source: .puntersEdge, winOdds: $0, placeOdds: nil, lastUpdated: raceDay) },
            form: form,
            finishingPosition: position
        )
    }

    /// - Returns: A race at `track` on `date` with the given runners.
    static func race(
        id: String = "race",
        track: String = "Randwick",
        number: Int = 1,
        name: String = "Test Handicap",
        type: RaceType = .handicap,
        distance: Int = 1600,
        date: Date = raceDay,
        runners: [Runner]
    ) -> Race {
        Race(id: id, meetingId: "\(track)-meeting", track: track, raceNumber: number, name: name,
             raceType: type, grade: .ungraded, distanceMetres: distance, startTime: date, runners: runners)
    }

    /// - Returns: Form made of past runs with these finishing positions, newest first.
    static func form(positions: [Int?], distance: Int = 1600, starts: Int? = nil, places: Int? = nil) -> FormRecord {
        let runs = positions.enumerated().map { index, position in
            PastRun(date: raceDay.addingTimeInterval(TimeInterval(-(index + 1) * 14 * 86_400)),
                    raceName: "Past \(index)", raceClass: nil, distanceMetres: distance, trackCondition: nil,
                    position: position, starters: 10, margin: nil, weight: nil, barrier: nil, jockey: nil,
                    startingPrice: nil, trackName: "Randwick")
        }
        let wins = positions.filter { $0 == 1 }.count
        let placed = places ?? positions.filter { ($0 ?? 99) <= 3 }.count
        let stats = CareerStats(starts: starts ?? positions.count, wins: wins, seconds: max(placed - wins, 0), thirds: 0)
        return FormRecord(careerStats: stats, pastRuns: runs)
    }
}

/// Calendar provider that serves fixed meetings and records the days asked for.
final class FakeCalendarProvider: RaceCalendarProviding, @unchecked Sendable {
    private let lock = NSLock()
    private let meetings: [Meeting]
    private var days: [Date] = []

    /// - Parameter meetings: Returned for every requested day.
    init(meetings: [Meeting]) {
        self.meetings = meetings
    }

    /// Days requested so far.
    var requestedDays: [Date] {
        lock.lock(); defer { lock.unlock() }
        return days
    }

    func meetings(on date: Date) async throws -> [Meeting] {
        record(date)
        return meetings
    }

    private func record(_ date: Date) {
        lock.withLock { days.append(date) }
    }
}
