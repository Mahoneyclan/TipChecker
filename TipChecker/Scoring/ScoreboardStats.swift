// ScoreboardStats.swift
// TipChecker · Scoring
//
// The Scoreboard's counts, computed from logged tips. Kept out of the view
// so the counting rules can be tested.

import Foundation

/// Win and place counts for the tip, the market favourite and the form
/// favourite, plus expected wins from the odds, over settled tips that
/// weren't scratched.
///
/// Why scratched tips are left out of every count, not just the tip's: a
/// scratched tip says nothing about the tipster's judgement, and dropping
/// the race from all three keeps the comparison like-for-like.
///
/// Tips logged after the race count like any other (owner's decision
/// 2026-11-01): History lost in the past has to be re-entered by hand.
struct ScoreboardStats: Equatable {
    /// Below this many counted tips the Scoreboard says it's too early to
    /// judge. Why 30: with fewer, a couple of results swing a strike rate
    /// by several points, so a difference from the favourite means little.
    static let minimumToJudge = 30

    /// Settled, non-scratched tips: the denominator of the tip's win rate.
    let counted: Int
    /// Counted tips that won.
    let tipWins: Int
    /// Counted tips with a known place result (see `TipRecord.friendTipPlaced`).
    let placeEligible: Int
    /// Place-eligible tips that placed.
    let tipPlaces: Int
    /// Counted tips whose market favourite is known and ran.
    let marketEligible: Int
    /// Of those, races the market favourite won.
    let marketWins: Int
    /// Counted tips whose form favourite is known and ran.
    let formEligible: Int
    /// Of those, races the form favourite won.
    let formWins: Int
    /// Counted tips saved with their odds (logged from 2026-11-01 on).
    let oddsEligible: Int
    /// Wins the odds expected from those tips: the sum of each tip's
    /// margin-free chance when it was chosen.
    let expectedWins: Double
    /// Odds-eligible tips that won, to compare with `expectedWins`.
    let oddsWins: Int
    /// Settled tips left out because the tip was scratched.
    let scratched: Int

    /// True while there are too few counted tips to judge the tipster.
    var tooFewToJudge: Bool { counted < Self.minimumToJudge }

    /// - Parameter records: Every logged tip; unsettled ones are ignored.
    init(records: [TipRecord]) {
        let settled = records.filter(\.isSettled)
        let counted = settled.filter { !$0.tipScratched }
        self.counted = counted.count
        tipWins = counted.filter { $0.friendTipWon == true }.count
        // A tip with no place result (position or field size unknown, or a
        // field under 5) is left out, not counted as unplaced.
        let placeResults = counted.compactMap(\.friendTipPlaced)
        placeEligible = placeResults.count
        tipPlaces = placeResults.filter { $0 }.count
        // A favourite that was scratched or isn't known has no result
        // (nil), so it is left out rather than counted as a loss.
        let market = counted.compactMap(\.marketFavouriteWon)
        marketEligible = market.count
        marketWins = market.filter { $0 }.count
        let form = counted.compactMap(\.formFavouriteWon)
        formEligible = form.count
        formWins = form.filter { $0 }.count
        let priced = counted.filter { $0.tipMarketProbabilityAtTip != nil }
        oddsEligible = priced.count
        expectedWins = priced.compactMap(\.tipMarketProbabilityAtTip).reduce(0, +)
        oddsWins = priced.filter { $0.friendTipWon == true }.count
        scratched = settled.count - counted.count
    }
}
