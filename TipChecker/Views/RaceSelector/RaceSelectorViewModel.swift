// RaceSelectorViewModel.swift
// TipChecker · Views/RaceSelector
//
// State and loading logic for the Races tab.

import Foundation
import Observation

/// Loads meetings for the selected date and guards against stale results.
/// Main-actor isolated: all state is UI state.
@MainActor
@Observable
final class RaceSelectorViewModel {
    /// Meetings for `loadedDate`; empty after a failed load.
    var meetings: [Meeting] = []
    /// The date `meetings` actually belongs to — lets the view refuse to
    /// render a result that arrived for a date the user has since
    /// navigated away from (see `load()`'s generation-token comment).
    private(set) var loadedDate: Date?
    /// True while the latest load is in flight.
    var isLoading = false
    /// Message from the latest failed load, shown in red; nil otherwise.
    var errorMessage: String?
    /// Technical detail for `errorMessage`, shown behind "Details"; nil when none.
    var errorDetails: String?
    /// Constrained by the view to 30 days back and 3 ahead — see
    /// `dateRange` in `RaceSelectorView`.
    ///
    /// Snapped to Sydney noon on every change: the `DatePicker` this
    /// binds to interprets a tapped day using the *device's* calendar,
    /// while `PuntersEdgeClient` interprets it in `Australia/Sydney` —
    /// harmless on a Sydney-set device, but a device in a different
    /// timezone (or Sydney itself during its October DST gap) could
    /// otherwise pick a UI date that the network layer silently
    /// resolves to a *different* Sydney day. Noon is outside every DST
    /// gap, so this holds regardless of device timezone or time of day.
    var selectedDate: Date = .now {
        didSet {
            let normalized = AUCalendar.sydneyNoon(for: selectedDate)
            if normalized != selectedDate {
                selectedDate = normalized
            }
        }
    }

    private var calendarProvider: RaceCalendarProviding
    /// Bumped on every `load()` call; a result only gets applied if this
    /// hasn't moved on since. Needed because two loads can legitimately
    /// overlap — switching dates fires a new one without waiting for an
    /// old one to finish, and `.refreshable` starts its own independent
    /// call that nothing else cancels — and a *settled* date's request
    /// (small, often disk-cached) can easily finish after a *live* date's
    /// slower network round trip that was actually started first. Without
    /// this, whichever finishes last wins regardless of which date the
    /// user is actually looking at by then, which is exactly how a stale
    /// past date's already-settled races (real winners) can silently
    /// replace what's on screen for the newly-selected date.
    private var loadToken = 0

    /// - Parameter calendarProvider: Initial provider (a placeholder until
    ///   the view swaps in the real one).
    init(calendarProvider: RaceCalendarProviding) {
        self.calendarProvider = calendarProvider
    }

    /// The view's `@State` is created before the environment is
    /// available, so the view starts this with a mock provider and swaps
    /// in the real one (if any) from `.task`.
    ///
    /// - Parameter provider: The provider for subsequent loads.
    func replaceCalendarProvider(_ provider: RaceCalendarProviding) {
        calendarProvider = provider
    }

    /// Fetches meetings for `selectedDate`. Only the most recent call's result is
    /// applied; cancellations are ignored, and other errors clear `meetings` and
    /// set `errorMessage` and `errorDetails`.
    func load() async {
        loadToken += 1
        let token = loadToken
        let date = selectedDate
        isLoading = true
        errorMessage = nil
        errorDetails = nil
        defer { if token == loadToken { isLoading = false } }
        do {
            let result = try await calendarProvider.meetings(on: date)
            guard token == loadToken else { return }
            meetings = result
            loadedDate = date
        } catch {
            guard token == loadToken else { return }
            // A cancelled request (superseded by a newer load) isn't a
            // real failure worth showing — surfacing it as a red error
            // banner during ordinary date-picker scrubbing would be
            // actively misleading.
            if Task.isCancelled || (error as? URLError)?.code == .cancelled || error is CancellationError {
                return
            }
            // A genuine failure must not leave the *previous* date's
            // meetings on screen — otherwise a network hiccup or decode
            // error right after switching dates silently shows the old
            // date's races (possibly already-settled, with real winners)
            // as if they belonged to the newly-selected one.
            meetings = []
            loadedDate = nil
            errorMessage = error.localizedDescription
            errorDetails = NetworkError.details(for: error)
        }
    }
}
