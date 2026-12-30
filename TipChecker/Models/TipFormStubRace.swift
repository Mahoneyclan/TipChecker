// TipFormStubRace.swift
// TipChecker · Models
//
// Rebuilds a minimal Race from a saved TipRecord so the Tipster tab
// can reuse the live form-loading and scoring code.

import Foundation

/// Reconstructs a minimal `Race` from an already-logged `TipRecord` so
/// the Tipster tab can reuse `FormDataProviding`/`FormScoreEngine`
/// exactly the way a live race does, without persisting a second copy
/// of past-run data on `TipRecord` itself. The form lookup reads `id`,
/// `track`, `startTime` and `raceNumber`; `raceType`/`grade`/
/// `distanceMetres` are unused placeholders here, since nothing in this
/// path touches `Race.bucketKey`.
enum TipFormStubRace {
    /// Builds the stub race.
    ///
    /// - Parameter record: A logged tip.
    /// - Returns: A `Race` whose runners are the record's saved field (plus the
    ///   tipped runner) and whose `startTime` is the record's race date.
    static func make(from record: TipRecord) -> Race {
        // Always include the friend's own tip even for a record logged
        // before `fieldRunnerNamesByNumber` existed (empty on those
        // rows) — otherwise this feature would silently do nothing for
        // any tip logged early in the app's life.
        var runnerNames = record.fieldRunnerNamesByNumber
        runnerNames[record.friendTipRunnerNumber] = record.friendTipRunnerName

        let runners = runnerNames.map { number, name in
            Runner(
                id: "\(record.raceId)-\(number)",
                raceId: record.raceId,
                number: number,
                name: name,
                barrier: nil,
                jockey: nil,
                trainer: nil,
                scratched: false,
                market: nil,
                form: nil
            )
        }

        return Race(
            id: record.raceId,
            meetingId: "",
            track: record.track,
            // Form for a race with no PuntersEdge id is looked up by venue,
            // day and race number; 0 (records before V5) finds nothing.
            raceNumber: record.raceNumber ?? 0,
            name: record.raceName,
            raceType: .handicap,
            grade: .ungraded,
            distanceMetres: 0,
            startTime: record.raceDate,
            runners: runners
        )
    }

    /// `bucketIdentifier` is `"<weightingClass>|<fieldSizeBucket>|<distanceBucket>"`
    /// (see `RaceBucketKey.stableIdentifier`) — the distance component is
    /// the only piece `FormScoreEngine.score` actually needs, so this
    /// parses just that rather than reconstructing the whole bucket key.
    ///
    /// - Parameter bucketIdentifier: A stored `TipRecord.bucketIdentifier`.
    /// - Returns: The distance bucket, or `.mile` if the identifier can't be parsed
    ///   (a neutral middle distance rather than failing).
    static func distanceBucket(from bucketIdentifier: String) -> DistanceBucket {
        bucketIdentifier.split(separator: "|").last
            .flatMap { DistanceBucket(rawValue: String($0)) } ?? .mile
    }
}
