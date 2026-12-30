// RaceSelectorView.swift
// TipChecker · Views/RaceSelector
//
// The Races tab: pick a day, see the next races to start and each course's
// Australian races at the selected tracks, and open a race.

import SwiftData
import SwiftUI

/// The Races tab, laid out as the approved redesign (docs/DECISIONS.md,
/// 2026-11-08). Shows meetings for the chosen Sydney date (30 days back to
/// 3 ahead), Australian racing only, filtered to the tracks selected in
/// Settings.
struct RaceSelectorView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openSetup) private var openSetup
    @State private var viewModel: RaceSelectorViewModel
    /// Logged tips, to mark tipped races. Few enough to keep in memory.
    @Query private var tips: [TipRecord]
    // Refreshed on every appearance (see `.onAppear` below), not just once
    // at init: these live in AppPreferences, plain UserDefaults values that
    // can't notify this view when they change on the Settings tab.
    @State private var trackWhitelist: Set<String> = AppPreferences.trackWhitelist
    @State private var showAllTracks = AppPreferences.showAllTracks

    /// Creates the view with a placeholder provider (see the comment inside).
    init() {
        // Placeholder provider; replaced in .task once environment is available,
        // since @State can't read the environment at init time.
        _viewModel = State(initialValue: RaceSelectorViewModel(calendarProvider: MockRaceCalendarProvider()))
    }

    /// Forward, `PuntersEdgeClient.maximumDaysAhead` days: race fields aren't
    /// published any earlier, on any plan. Backward, `/results` only has
    /// races from when PuntersEdge started tracking their odds, in practice a
    /// few weeks, so 30 days is the outer bound.
    private var dateRange: ClosedRange<Date> {
        let today = AUCalendar.startOfDay(for: .now)
        let start = AUCalendar.calendar.date(byAdding: .day, value: -30, to: today) ?? today
        let end = AUCalendar.calendar.date(byAdding: .day, value: PuntersEdgeClient.maximumDaysAhead, to: today) ?? today
        return start...end
    }

    private var isPastDate: Bool {
        viewModel.selectedDate < AUCalendar.startOfDay(for: .now)
    }

    private var isToday: Bool {
        AUCalendar.isSameDay(viewModel.selectedDate, .now)
    }

    /// True once `viewModel.meetings` belongs to the selected date — false
    /// while a newer load is in flight (or failed), which is exactly when the
    /// old date's meetings must not show under the new date.
    private var meetingsMatchSelectedDate: Bool {
        guard let loadedDate = viewModel.loadedDate else { return false }
        return AUCalendar.isSameDay(loadedDate, viewModel.selectedDate)
    }

    /// The meetings to show (`RaceListFilter`) — filtered here, not via a
    /// network parameter, so flipping a track toggle needs no fetch.
    private var countryGroups: [RaceListFilter.CountryGroup] {
        guard meetingsMatchSelectedDate else { return [] }
        return RaceListFilter.groups(viewModel.meetings, countries: AppPreferences.selectedCountries, trackWhitelist: trackWhitelist, showAllTracks: showAllTracks)
    }

    /// The chosen tracks not racing, and the hidden courses that are; empty
    /// when "All" is on.
    private var trackSummary: (notRacing: [String], alsoRacing: [String]) {
        guard meetingsMatchSelectedDate, !showAllTracks else { return ([], []) }
        return (RaceListFilter.notRacing(viewModel.meetings, trackWhitelist: trackWhitelist),
                RaceListFilter.alsoRacing(viewModel.meetings, trackWhitelist: trackWhitelist))
    }

    /// The friend's tipped horse for a race, if one is logged.
    private func tipName(for race: Race) -> String? {
        tips.first { $0.isLogged(for: race) }?.friendTipRunnerName
    }

    /// The day buttons, notices, next races, courses and tracks summary.
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                DayChipBar(selectedDate: $viewModel.selectedDate, range: dateRange)

                if environment.isUsingMockData {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Showing sample races. Add a free PuntersEdge key for live races.", systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Set Up PuntersEdge", action: { openSetup() })
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .card()
                }

                if let errorMessage = viewModel.errorMessage {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                        if let errorDetails = viewModel.errorDetails {
                            ErrorDetailsDisclosure(details: errorDetails)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .card()
                }

                let upcoming = isToday ? RaceListFilter.nextToStart(in: countryGroups, now: .now) : []
                if !upcoming.isEmpty {
                    SectionLabel(text: "Next to start")
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(upcoming) { race in
                            NavigationLink(value: race) {
                                NextToStartCard(race: race, tipName: tipName(for: race))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                ForEach(countryGroups) { group in
                    ForEach(group.meetings) { meeting in
                        MeetingCard(meeting: meeting, tipName: tipName(for:))
                    }
                }

                let summary = trackSummary
                if !summary.notRacing.isEmpty || !summary.alsoRacing.isEmpty {
                    TracksSummaryCard(isToday: isToday, notRacing: summary.notRacing, alsoRacing: summary.alsoRacing) {
                        AppPreferences.showAllTracks = true
                        showAllTracks = true
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Racing")
        .navigationDestination(for: Race.self) { race in
            RaceDetailScreen(race: race, meetings: countryGroups.flatMap(\.meetings))
        }
        .overlay { emptyState }
        // A button, not pull-to-refresh: each reload costs PuntersEdge
        // credits, so it shouldn't happen from a stray swipe.
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await viewModel.load() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isLoading)
            }
        }
        // Single keyed task covers both the initial load and reloading when
        // the date changes — `.task(id:)` already fires once on first
        // appearance, so a separate unkeyed `.task` would race and could
        // load with the placeholder mock provider.
        .task(id: viewModel.selectedDate) {
            viewModel.replaceCalendarProvider(environment.calendarProvider)
            await viewModel.load()
        }
        .onAppear {
            trackWhitelist = AppPreferences.trackWhitelist
            showAllTracks = AppPreferences.showAllTracks
        }
    }

    /// Loading, and the reasons a day can be empty. "Nothing at your tracks"
    /// isn't here: the tracks summary card says which courses are racing.
    @ViewBuilder
    private var emptyState: some View {
        let nothingFetched = !meetingsMatchSelectedDate || viewModel.meetings.isEmpty
        if viewModel.isLoading && !meetingsMatchSelectedDate {
            ProgressView()
        } else if !viewModel.isLoading && viewModel.errorMessage == nil && nothingFetched {
            if isPastDate {
                // Empty there means PuntersEdge didn't track that day's races
                // (results only exist from when it started tracking a race's
                // odds), not "not published yet".
                ContentUnavailableView(
                    "No results tracked for this date",
                    systemImage: "flag.checkered",
                    description: Text("PuntersEdge only has results for races it was tracking, so some past dates are empty.")
                )
            } else {
                ContentUnavailableView(
                    "No races published yet for this date",
                    systemImage: "flag.checkered",
                    description: Text("PuntersEdge's feed fills in as race day approaches. Check back later.")
                )
            }
        } else if !viewModel.isLoading && meetingsMatchSelectedDate && countryGroups.isEmpty
                    && trackSummary.alsoRacing.isEmpty && viewModel.errorMessage == nil {
            ContentUnavailableView(
                "No races at your tracks",
                systemImage: "flag.checkered",
                description: Text("Change your tracks in Settings › Tracks, or switch on All.")
            )
        }
    }
}

#Preview {
    NavigationStack {
        RaceSelectorView()
    }
    .environment(AppEnvironment(useMocks: true))
    .modelContainer(PersistenceController.makeInMemoryContainer())
}
