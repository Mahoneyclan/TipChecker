// RunnerBadgesTests.swift
// TipCheckerTests
//
// The runner cards' recent-finishes string and form labels.

import Testing
@testable import TipChecker

/// Tests for `RunnerBadges`.
struct RunnerBadgesTests {
    @Test func lastStartsReadOldestToNewestWithTensAsZeroAndNoPlacingAsX() {
        // TestData.form takes positions newest first.
        let form = TestData.form(positions: [2, 1, nil, 12, 9, 4])
        #expect(RunnerBadges.lastStarts(form) == "90x12")
        #expect(RunnerBadges.lastStarts(nil) == nil)
        #expect(RunnerBadges.lastStarts(TestData.form(positions: [])) == nil)
    }

    @Test func labelsNeedAWinLastStartOrHalfTheStartsPlaced() {
        #expect(RunnerBadges.labels(TestData.form(positions: [1, 5, 6, 7])) == ["Won last start"])
        #expect(RunnerBadges.labels(TestData.form(positions: [2, 3, 6, 7])) == ["Places often"])
        #expect(RunnerBadges.labels(TestData.form(positions: [1, 2, 3, 7])) == ["Won last start", "Places often"])
        // Three starts is too few to call "often".
        #expect(RunnerBadges.labels(TestData.form(positions: [2, 3, 6])) == [])
        #expect(RunnerBadges.labels(nil) == [])
    }
}
