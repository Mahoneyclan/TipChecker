// FormScoringTests.swift
// TipCheckerTests
//
// Tests for FormScoreEngine and FormComparisonExplainer.

import Foundation
import Testing
@testable import TipChecker

/// Form ranking and its plain-English explanation.
struct FormScoringTests {
    @Test func recentWinnerOutranksAPoorRecentRecord() {
        let runners = [
            TestData.runner(1, form: TestData.form(positions: [8, 9, 7, 10])),
            TestData.runner(2, form: TestData.form(positions: [1, 2, 1, 3])),
        ]
        let scores = FormScoreEngine.score(runners: runners, currentDistanceBucket: .mile)
        #expect(scores.first { $0.runnerId == "race-2" }?.rank == 1)
        #expect(scores.first { $0.runnerId == "race-1" }?.rank == 2)
    }

    @Test func scratchedRunnersAndRunnersWithoutFormAreLeftOut() {
        let runners = [
            TestData.runner(1, form: TestData.form(positions: [1]), scratched: true),
            TestData.runner(2),
            TestData.runner(3, form: TestData.form(positions: [2])),
        ]
        let scores = FormScoreEngine.score(runners: runners, currentDistanceBucket: .mile)
        #expect(scores.map(\.runnerId) == ["race-3"])
    }

    @Test func noRunsAtTheDistanceIsNeutralNotPenalised() {
        let detail = FormScoreEngine.distanceSuitabilityDetail(TestData.form(positions: [1, 1], distance: 1000).pastRuns, currentBucket: .staying)
        #expect(detail.total == 0)
        #expect(detail.rate == 0.5)
    }

    @Test func classSuitabilityShrinksSmallSamplesTowardThePrior() {
        #expect(FormScoreEngine.classSuitabilityComponent(CareerStats(starts: 0, wins: 0, seconds: 0, thirds: 0)) == 0.3)
        let oneWin = FormScoreEngine.classSuitabilityComponent(CareerStats(starts: 1, wins: 1, seconds: 0, thirds: 0))
        #expect(oneWin > 0.3 && oneWin < 0.5)
    }

    @Test func pointsForPositionMatchesTheDocumentedScale() {
        #expect([1, 2, 3, 4, 5, nil].map(FormScoreEngine.pointsForPosition) == [4, 3, 2, 1, 0, 0])
    }

    @Test func recentFormLineIsNewestFirstAndCappedAtFive() {
        let line = FormScoreEngine.recentFormLine(TestData.form(positions: [1, 2, 3, 4, 5, 6]).pastRuns)
        #expect(line == [1, 2, 3, 4, 5])
    }

    @Test func explanationCreditsTheRunnerWithBetterRecentForm() throws {
        let strong = TestData.runner(1, name: "Strong", form: TestData.form(positions: [1, 1, 2]))
        let weak = TestData.runner(2, name: "Weak", form: TestData.form(positions: [9, 8, 10]))
        let scores = FormScoreEngine.score(runners: [strong, weak], currentDistanceBucket: .mile)
        let explanation = FormComparisonExplainer.explain(
            subject: try context(for: weak, scores: scores),
            against: try context(for: strong, scores: scores),
            currentDistanceBucket: .mile
        )
        #expect(explanation.betterRunnerId == strong.id)
        #expect(!explanation.isTie)
        #expect(explanation.headline.hasPrefix("No. 1 Strong has the stronger form"))
        #expect(explanation.reasons.first?.hasPrefix("Recent form favours No. 1 Strong") == true)
    }

    @Test func identicalFormIsATie() throws {
        let a = TestData.runner(1, form: TestData.form(positions: [2, 3]))
        let b = TestData.runner(2, form: TestData.form(positions: [2, 3]))
        let scores = FormScoreEngine.score(runners: [a, b], currentDistanceBucket: .mile)
        let explanation = FormComparisonExplainer.explain(
            subject: try context(for: a, scores: scores), against: try context(for: b, scores: scores), currentDistanceBucket: .mile)
        #expect(explanation.isTie)
        #expect(explanation.headline.hasSuffix("are close on form."))
    }

    private func context(for runner: Runner, scores: [FormScore]) throws -> FormComparisonExplainer.RunnerFormContext {
        let form = try #require(runner.form)
        let score = try #require(scores.first { $0.runnerId == runner.id })
        return .init(runnerId: runner.id, displayName: "No. \(runner.number) \(runner.name)", score: score,
                     careerStats: form.careerStats, pastRuns: form.pastRuns)
    }
}
