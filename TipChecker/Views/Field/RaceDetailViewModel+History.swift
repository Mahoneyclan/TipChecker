// RaceDetailViewModel+History.swift
// TipChecker · Views/Field
//
// Saving the race's tip to History: building the TipRecord and keeping
// the race's single record in sync.

import Foundation
import SwiftData

extension RaceDetailViewModel {
    /// Upsert, not insert: a race gets exactly one `TipRecord`. If one
    /// already exists, it is updated by `TipRecord.merge(_:raceHasStarted:)`
    /// (which keeps the "at tip" snapshot frozen) rather than inserting a
    /// second record that would double-weight this race in every
    /// Scoreboard strike rate. Does nothing until a tip is chosen.
    ///
    /// - Parameters:
    ///   - existing: This race's saved record, if any.
    ///   - context: Where a new record is inserted; saved afterwards. A
    ///     failed save is rolled back and shown as a warning on this screen,
    ///     so the tip never looks logged when it isn't; tapping the tip
    ///     again retries.
    func syncRecord(existing: TipRecord?, in context: ModelContext) {
        guard let latest = makeTipRecord() else { return }
        if let existing {
            existing.merge(latest, raceHasStarted: race.startTime <= .now)
        } else {
            context.insert(latest)
        }
        do {
            try context.save()
            providerWarnings.removeAll { $0.message == Self.saveFailedMessage }
        } catch {
            context.rollback()
            if !providerWarnings.contains(where: { $0.message == Self.saveFailedMessage }) {
                providerWarnings.append(ProviderWarning(message: Self.saveFailedMessage, details: error.localizedDescription))
            }
        }
    }

    /// Clears the tip and deletes this race's record, for a runner tapped by
    /// mistake. The caller confirms first: the record (and any result
    /// typed into it) is gone for good.
    ///
    /// - Parameters:
    ///   - existing: This race's saved record, if any.
    ///   - context: Where the record is deleted and saved. On a failed save
    ///     the delete is rolled back, the tip stays set and a warning says so.
    func removeTip(existing: TipRecord?, in context: ModelContext) {
        if let existing {
            context.delete(existing)
            do {
                try context.save()
            } catch {
                context.rollback()
                providerWarnings.append(ProviderWarning(message: Self.removeFailedMessage, details: error.localizedDescription))
                return
            }
        }
        providerWarnings.removeAll { $0.message == Self.removeFailedMessage }
        friendTipRunnerNumber = nil
    }

    /// Warning shown when a tip couldn't be removed from History.
    static let removeFailedMessage = "History: couldn't remove this tip. Try again."

    /// Warning shown when the tip couldn't be saved to History.
    static let saveFailedMessage = "History: couldn't save this tip. Tap the runner again to retry."


    /// Builds a new `TipRecord` from the current tip and scores. For a
    /// settled race the result is filled in immediately. The caller inserts it.
    ///
    /// - Returns: The record, or nil if no valid tip is selected.
    func makeTipRecord() -> TipRecord? {
        guard let friendTip = friendTipRunnerNumber,
              let friendRunner = runner(number: friendTip) else { return nil }

        // The market favourite: the Scoreboard compares the tip against
        // "back the favourite".
        let marketFavourite = marketScores.min(by: { $0.marketRank < $1.marketRank })
            .flatMap { score in race.runners.first { $0.id == score.runnerId }?.number }
        let formFavourite = formScores.min(by: { $0.rank < $1.rank })
            .flatMap { score in race.runners.first { $0.id == score.runnerId }?.number }

        let record = TipRecord(
            raceId: race.id,
            raceName: race.name,
            track: race.track,
            raceDate: race.startTime,
            bucketIdentifier: race.bucketKey.stableIdentifier,
            friendTipRunnerNumber: friendTip,
            friendTipRunnerName: friendRunner.name,
            marketRankAtTip: marketScore(forRunnerNumber: friendTip)?.marketRank,
            formRankAtTip: formScore(forRunnerNumber: friendTip)?.rank,
            marketFavouriteRunnerNumber: marketFavourite,
            formFavouriteRunnerNumber: formFavourite,
            // `uniquingKeysWith`, not `uniqueKeysWithValues`: a duplicate
            // runner number (malformed upstream data) would otherwise
            // trap this rather than just producing an odd-looking record.
            fieldRunnerNamesByNumber: Dictionary(race.runners.map { ($0.number, $0.name) }, uniquingKeysWith: { first, _ in first })
        )

        record.raceNumber = race.raceNumber
        // Saved as one set, only when the tip is priced and scored. For a
        // race already run (re-entering lost history) this is its starting
        // price, and says so.
        if let price = friendRunner.market, let score = marketScore(forRunnerNumber: friendTip) {
            record.tipOddsAtTip = price.winOdds
            record.tipMarketProbabilityAtTip = score.marketProbability
            record.tipOddsSourceRaw = price.source.rawValue
            record.marketFromStartingPrice = race.isSettled
        }

        // A settled race already has the real result on hand — logging
        // it can settle it in the same step instead of sending the user
        // to SettleResultView to type in what this screen already knows.
        if race.isSettled {
            record.applyResult(from: race)
        } else {
            // Captured for live races too, since results may not carry a
            // full field later (see `TipRecord.applyResult`).
            record.fieldSizeAtJump = race.fieldSize
        }

        return record
    }
}
