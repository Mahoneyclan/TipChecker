// TipFormListViewModel.swift
// TipChecker · Views/TipForm
//
// Loads and caches form for logged tips, for the Tipster tab.

import Foundation
import Observation

/// Loads form for logged tips once per record and keeps it for the tab's lifetime.
/// Main-actor isolated: all state is UI state.
@MainActor
@Observable
final class TipFormListViewModel {
    /// Form results for one logged tip's race — `runners` is the stub
    /// field (see `TipFormStubRace`) with `.form` populated wherever
    /// `FormDataProviding` matched a runner, and `fieldScores` is that
    /// field ranked exactly the way a live race's Form section is.
    struct FriendTipForm {
        /// The stub field with form attached where found.
        let runners: [Runner]
        /// Form ranks for runners with form.
        let fieldScores: [FormScore]
        /// Message to show when no form was found or loading failed.
        let warning: String?
    }

    /// Loaded form, keyed by `TipRecord.id`.
    private(set) var formByRecordId: [UUID: FriendTipForm] = [:]
    /// Records whose form is loading now.
    private(set) var loadingRecordIds: Set<UUID> = []
    /// Records whose last lookup failed; retried on the next visit.
    private var failedRecordIds: Set<UUID> = []

    private var formProvider: FormDataProviding?

    /// Sets the form source. Loads do nothing until this is called.
    ///
    /// - Parameter formProvider: Where form comes from.
    func configure(formProvider: FormDataProviding) {
        self.formProvider = formProvider
    }

    /// Loads form for a record's field. Safe to call repeatedly (it runs
    /// from `TipFormDetailView`'s `.task` on every visit): a loaded result
    /// is kept for the session, while a failed one is shown as the result's
    /// `warning` and retried on the next visit (e.g. once back online).
    ///
    /// - Parameter record: The logged tip.
    func loadFormIfNeeded(for record: TipRecord) async {
        guard formByRecordId[record.id] == nil || failedRecordIds.contains(record.id),
              !loadingRecordIds.contains(record.id),
              let formProvider else { return }
        loadingRecordIds.insert(record.id)
        defer { loadingRecordIds.remove(record.id) }

        let stubRace = TipFormStubRace.make(from: record)
        do {
            let matches = try await formProvider.formRecords(for: stubRace)
            var runners = stubRace.runners
            for index in runners.indices {
                runners[index].form = matches[runners[index].number]
            }
            let distanceBucket = TipFormStubRace.distanceBucket(from: record.bucketIdentifier)
            let scores = FormScoreEngine.score(runners: runners, currentDistanceBucket: distanceBucket)
            formByRecordId[record.id] = FriendTipForm(
                runners: runners,
                fieldScores: scores,
                warning: scores.isEmpty ? "No past-performance data found for this race." : nil
            )
            failedRecordIds.remove(record.id)
        } catch {
            formByRecordId[record.id] = FriendTipForm(runners: stubRace.runners, fieldScores: [], warning: error.localizedDescription)
            failedRecordIds.insert(record.id)
        }
    }
}
