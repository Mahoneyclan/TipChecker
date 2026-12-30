// RunnerSortOrderTests.swift
// TipCheckerTests
//
// Tests for Race Detail's runner sort orders and which one a race opens with.

import Foundation
import Testing
@testable import TipChecker

/// `RunnerSortOrder`.
struct RunnerSortOrderTests {
    /// Runner 4 is scratched; runner 3 is unpriced and has no form; 1 and 5
    /// share form rank 2; runner 5 finished first, runner 2 second.
    private let field = [
        TestData.runner(1),
        TestData.runner(2, position: 2),
        TestData.runner(3),
        TestData.runner(4, scratched: true),
        TestData.runner(5, position: 1),
    ]
    private let marketRanks = [1: 3, 2: 1, 5: 2]
    private let formRanks = [1: 2, 2: 1, 5: 2]

    @Test(arguments: [
        (RunnerSortOrder.number, [1, 2, 3, 5, 4]),
        (.market, [2, 5, 1, 3, 4]),   // unpriced 3 after the priced, scratched 4 last
        (.form, [2, 1, 5, 3, 4]),     // tie on form rank 2: number order
        (.result, [5, 2, 1, 3, 4]),   // unplaced in number order
    ])
    func eachOrderPutsScratchedLastAndUnrankedAfterTheRanked(order: RunnerSortOrder, expected: [Int]) {
        let sorted = order.sorted(
            field,
            marketRank: { marketRanks[$0.number] },
            formRank: { formRanks[$0.number] }
        )
        #expect(sorted.map(\.number) == expected)
    }

    @Test func aRaceAlreadyRunOpensInFinishingOrderOthersWithTheLastChoice() {
        #expect(RunnerSortOrder.initial(raceIsSettled: true, lastChoice: .market) == .result)
        #expect(RunnerSortOrder.initial(raceIsSettled: false, lastChoice: .form) == .form)
        #expect(RunnerSortOrder.initial(raceIsSettled: false, lastChoice: .result) == .number)
        #expect(!RunnerSortOrder.options(raceIsSettled: false).contains(.result))
        #expect(RunnerSortOrder.options(raceIsSettled: true).first == .result)
    }
}
