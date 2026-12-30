// HistoryListTests.swift
// TipCheckerTests
//
// History's rules: each tip's outcome, the filters, grouping by day and the
// row wording.

import Foundation
import Testing
@testable import TipChecker

/// Tests for `TipOutcome`, `HistoryFilter` and `HistoryList`.
@MainActor
struct HistoryListTests {
    /// 11 am Sydney on the race day; tips below start an hour either side.
    private let now = TestData.raceDay

    private func record(hoursFromNow: Double = -1, placings: [Int] = [], position: Int? = nil,
                        scratched: Bool = false, track: String = "Randwick") -> TipRecord {
        let record = TipRecord(
            raceId: UUID().uuidString, raceName: "The Everest", track: track,
            raceDate: now.addingTimeInterval(hoursFromNow * 3600),
            bucketIdentifier: "b", friendTipRunnerNumber: 2, friendTipRunnerName: "Il Cubo",
            marketRankAtTip: 1, formRankAtTip: 3,
            marketFavouriteRunnerNumber: 2, formFavouriteRunnerNumber: 4,
            actualPlacings: placings
        )
        record.finishingPosition = position
        record.fieldSizeAtJump = 10
        record.tipScratched = scratched
        record.raceNumber = 3
        record.tipOddsAtTip = 2.4
        return record
    }

    @Test func outcomeFollowsTheResultOrTheClock() {
        #expect(TipOutcome(record(hoursFromNow: 1), now: now) == .upcoming)
        #expect(TipOutcome(record(hoursFromNow: -1), now: now) == .needsResult)
        #expect(TipOutcome(record(placings: [2, 1, 3], position: 1), now: now) == .won)
        #expect(TipOutcome(record(placings: [1, 2, 3], position: 2), now: now) == .placed)
        #expect(TipOutcome(record(placings: [1, 3, 4], position: 7), now: now) == .lost)
        #expect(TipOutcome(record(placings: [1, 3, 4], scratched: true), now: now) == .scratched)
    }

    @Test func filtersCountAndGroupNewestDayFirstRacesInOrder() {
        let later = record(hoursFromNow: 2)
        let soon = record(hoursFromNow: 1)
        let waiting = record(hoursFromNow: -1)
        let yesterday = record(hoursFromNow: -24, placings: [2, 1, 3], position: 1)
        let all = [yesterday, later, waiting, soon]

        #expect(HistoryList.count(all, filter: .needsResult, now: now) == 1)
        #expect(HistoryList.count(all, filter: .upcoming, now: now) == 2)

        let groups = HistoryList.groups(all, filter: .all, now: now)
        #expect(groups.map(\.records.count) == [3, 1])
        #expect(groups[0].records.map(\.id) == [waiting.id, soon.id, later.id])
        #expect(groups[0].title.hasPrefix("Today · "))
        #expect(!groups[1].title.hasPrefix("Today"))
        #expect(HistoryList.groups(all, filter: .upcoming, now: now).flatMap(\.records).map(\.id) == [soon.id, later.id])
    }

    @Test func detailLineSaysWhatMattersForEachOutcome() {
        let upcoming = HistoryList.detailLine(record(hoursFromNow: 1), now: now)
        #expect(upcoming.hasPrefix("Randwick R3 · "))
        #expect(upcoming.hasSuffix(" · $2.40, market 1st"))
        #expect(HistoryList.detailLine(record(hoursFromNow: -1, track: "Alice Springs"), now: now)
                == "Alice Springs R3 · no result found")
        #expect(HistoryList.detailLine(record(placings: [1, 2, 3], position: 2), now: now)
                == "Randwick R3 · $2.40, market 1st · ran 2nd")
        #expect(HistoryList.detailLine(record(placings: [2, 1, 3], position: 1), now: now)
                == "Randwick R3 · $2.40, market 1st")
    }
}
