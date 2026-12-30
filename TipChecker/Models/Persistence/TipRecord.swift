// TipRecord.swift
// TipChecker · Models/Persistence
//
// SwiftData model for one logged tip and, once the race is run, its
// result. The source of the History, Scoreboard and Tipster tabs.

import Foundation
import SwiftData

/// One logged race: the friend's tip, where it ranked on both scores at
/// the time it was logged, and the
/// actual result once known. This is the on-device history the
/// Scoreboard view reads from — SwiftData, no sync, single device.
///
/// - Important: Stored properties are part of `TipCheckerSchemaV5`. Any
///   change needs a new `VersionedSchema` and a migration stage in
///   `PersistenceController.swift`. Not thread-safe: use on the main actor
///   through a `ModelContext`.
@Model
final class TipRecord {
    /// Random identifier assigned when the tip is logged.
    var id: UUID
    /// Provider race id at logging time. Settled results may use a different id,
    /// so auto-settlement matches by track and runner name instead.
    var raceId: String
    /// Race name at logging time.
    var raceName: String
    /// Venue name; used with the tipped runner's name to match a settled result.
    var track: String
    /// Race start time.
    var raceDate: Date
    /// `RaceBucketKey.stableIdentifier` of the race at logging time.
    var bucketIdentifier: String

    /// Saddlecloth number of the friend's tip.
    var friendTipRunnerNumber: Int
    /// Name of the friend's tip; the more reliable key when settling.
    var friendTipRunnerName: String

    /// 1-based rank of the friend's tip on each score at logging time
    /// (1 = top ranked). Frozen once set; nil if that score wasn't available
    /// before the race started. See `merge(_:raceHasStarted:)`.
    var marketRankAtTip: Int?
    /// 1-based rank of the friend's tip on the form score; see `marketRankAtTip`.
    var formRankAtTip: Int?

    /// The runner number ranked #1 by each score at logging time — may or
    /// may not be the friend's tip. Recorded so the Scoreboard can compare
    /// the friend's strike rate against "always back the market favourite"
    /// and "always back the form favourite" as independent baselines.
    var marketFavouriteRunnerNumber: Int?
    /// Runner number ranked #1 on form; see `marketFavouriteRunnerNumber`.
    var formFavouriteRunnerNumber: Int?

    /// Snapshot of every runner's name by number, taken when the tip was
    /// logged — lets SettleResultView show "No. 6 Silvanito" instead of
    /// a bare number when typing in the actual result, without needing
    /// to refetch the race (which could be long past, or gone from any
    /// provider's window, by the time you settle it). Empty for records
    /// created before this field existed; the UI just shows the number
    /// alone in that case, no crash.
    var fieldRunnerNamesByNumber: [Int: String] = [:]

    /// Finishing order (runner numbers), first three placegetters, filled
    /// in once the race has been run. Empty until then.
    var actualPlacings: [Int]

    /// Official finishing position of the friend's tip, once known. Nil
    /// for unsettled records and for any record settled before this
    /// field existed — those show "—" for place rather than a guess.
    /// Two runners can share a position in a dead heat.
    var finishingPosition: Int? = nil

    /// Runners at the jump, after scratchings. Decides how many places
    /// pay (see `placed(finishingPosition:fieldSize:)`).
    var fieldSizeAtJump: Int? = nil

    /// True when the tip was scratched (didn't start). Such a tip is void:
    /// left out of every Scoreboard strike rate rather than counted as a
    /// loss. Set by `applyResult(from:)` or Settle Result. Added in V3;
    /// older records default to false.
    ///
    /// - Important: Stored name; never rename.
    var tipScratched: Bool = false

    // MARK: - Added in V4 (all optional or defaulted; never rename)

    /// Decimal win odds of the tip when it was chosen; nil when it was
    /// unpriced, or the record predates V4.
    var tipOddsAtTip: Double? = nil
    /// The tip's win chance implied by those odds with the margin removed
    /// (0–1). Summed over tips, it is the Scoreboard's "expected wins".
    var tipMarketProbabilityAtTip: Double? = nil
    /// `MarketPrice.Source` raw value of `tipOddsAtTip`; see `tipOddsSource`.
    var tipOddsSourceRaw: String? = nil
    /// Official position of the market favourite at logging time, once
    /// known; handles a dead heat for first.
    var marketFavouritePosition: Int? = nil
    /// Official position of the form favourite at logging time, once known.
    var formFavouritePosition: Int? = nil
    /// True when the market favourite was scratched: that baseline is void
    /// for this race rather than a loss.
    var marketFavouriteScratched: Bool = false
    /// True when the form favourite was scratched; see `marketFavouriteScratched`.
    var formFavouriteScratched: Bool = false
    /// `ResultSource` raw value of the result; see `resultSource`.
    var resultSourceRaw: String? = nil

    // MARK: - Added in V5 (optional or defaulted; never rename)

    /// Race number at the meeting; nil for records before V5. Needed to
    /// look up form for a race that has no PuntersEdge id.
    var raceNumber: Int? = nil
    /// True when the market snapshot (rank, favourite, odds and chance)
    /// came from the starting prices at settlement, because nothing was
    /// captured before the jump, or the tip was logged on a race already
    /// run. See `TipRecord.applyStartingPrices(from:)`.
    var marketFromStartingPrice: Bool = false

    /// Optional free-text notes typed in Settle Result.
    var notes: String?
    /// When the tip was first logged.
    var createdAt: Date

    /// Creates a record for a newly logged tip. Result fields start empty.
    ///
    /// - Parameters:
    ///   - raceId: Provider race id.
    ///   - raceName: Race name.
    ///   - track: Venue name.
    ///   - raceDate: Race start time.
    ///   - bucketIdentifier: The race's reference-class bucket identifier.
    ///   - friendTipRunnerNumber: The tipped runner's number.
    ///   - friendTipRunnerName: The tipped runner's name.
    ///   - marketRankAtTip: The tip's market rank, if scored.
    ///   - formRankAtTip: The tip's form rank, if scored.
    ///   - marketFavouriteRunnerNumber: The market's top-ranked runner, if known.
    ///   - formFavouriteRunnerNumber: The form score's top-ranked runner, if known.
    ///   - actualPlacings: Top-three runner numbers, if already known.
    ///   - fieldRunnerNamesByNumber: Name of every runner by number.
    ///   - notes: Optional notes.
    init(
        raceId: String,
        raceName: String,
        track: String,
        raceDate: Date,
        bucketIdentifier: String,
        friendTipRunnerNumber: Int,
        friendTipRunnerName: String,
        marketRankAtTip: Int?,
        formRankAtTip: Int?,
        marketFavouriteRunnerNumber: Int? = nil,
        formFavouriteRunnerNumber: Int? = nil,
        actualPlacings: [Int] = [],
        fieldRunnerNamesByNumber: [Int: String] = [:],
        notes: String? = nil
    ) {
        self.id = UUID()
        self.raceId = raceId
        self.raceName = raceName
        self.track = track
        self.raceDate = raceDate
        self.bucketIdentifier = bucketIdentifier
        self.friendTipRunnerNumber = friendTipRunnerNumber
        self.friendTipRunnerName = friendTipRunnerName
        self.marketRankAtTip = marketRankAtTip
        self.formRankAtTip = formRankAtTip
        self.marketFavouriteRunnerNumber = marketFavouriteRunnerNumber
        self.formFavouriteRunnerNumber = formFavouriteRunnerNumber
        self.actualPlacings = actualPlacings
        self.fieldRunnerNamesByNumber = fieldRunnerNamesByNumber
        self.notes = notes
        self.createdAt = .now
    }

    /// Provider of `tipOddsAtTip`; nil if unknown.
    var tipOddsSource: MarketPrice.Source? {
        tipOddsSourceRaw.flatMap(MarketPrice.Source.init(rawValue:))
    }

    /// "Odds $4.50 (PuntersEdge)" for odds saved before the jump, or
    /// "SP $4.50" for the starting price; nil when no price was saved.
    var oddsSummary: String? {
        guard let tipOddsAtTip else { return nil }
        let price = String(format: "%.2f", tipOddsAtTip)
        if marketFromStartingPrice { return "SP $\(price)" }
        switch tipOddsSource {
        case .betfair?: return "Odds $\(price) (Betfair)"
        case .puntersEdge?: return "Odds $\(price) (PuntersEdge)"
        case nil: return "Odds $\(price)"
        }
    }

    /// Where the result came from; nil when unsettled or not recorded.
    var resultSource: ResultSource? {
        get { resultSourceRaw.flatMap(ResultSource.init(rawValue:)) }
        set { resultSourceRaw = newValue?.rawValue }
    }

    /// True once a result (top-three placings) has been recorded.
    var isSettled: Bool { !actualPlacings.isEmpty }

    /// Prefers `finishingPosition` when it's known — that's the only
    /// source that handles a dead heat for first — and falls back to
    /// `actualPlacings` for records settled before it existed. There's
    /// no stored win flag, so the two can't drift apart.
    ///
    /// Nil until the race is settled.
    var friendTipWon: Bool? {
        if let finishingPosition { return finishingPosition == 1 }
        guard isSettled else { return nil }
        return actualPlacings.first == friendTipRunnerNumber
    }

    /// Nil when there's no place result to report: position or field
    /// size unknown, or a field too small for places to be paid.
    var friendTipPlaced: Bool? {
        Self.placed(finishingPosition: finishingPosition, fieldSize: fieldSizeAtJump)
    }

    /// Standard Australian place rule: no place betting under 5 runners,
    /// two places for 5–7 runners, three places for 8 or more. A dead
    /// heat needs no special handling — tied runners share a position.
    ///
    /// - Parameters:
    ///   - finishingPosition: The runner's official position, if known.
    ///   - fieldSize: Runners at the jump, if known.
    /// - Returns: Whether the runner placed, or nil when either input is
    ///   unknown or the field is under 5 (no place betting).
    static func placed(finishingPosition: Int?, fieldSize: Int?) -> Bool? {
        guard let finishingPosition, let fieldSize else { return nil }
        switch fieldSize {
        case ..<5: return nil
        case 5...7: return finishingPosition <= 2
        default: return finishingPosition <= 3
        }
    }
}
