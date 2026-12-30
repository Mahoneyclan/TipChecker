// RaceDetailView.swift
// TipChecker · Views/Field
//
// Race Detail, laid out as the approved redesign (docs/DECISIONS.md,
// 2026-11-08): the race, the friend's-tip card, the field as runner cards,
// then the form comparison and reference class. Selecting a tip saves it to
// History automatically.

import SwiftUI
import SwiftData

/// One race. "Set as friend's tip" on a runner creates or updates this race's
/// single `TipRecord`; tapping the tip's button again offers to remove it.
struct RaceDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel: RaceDetailViewModel
    // Backed by a query rather than local @State: @State resets on every
    // navigation, so a re-entered race would forget it was already
    // logged and `syncRecordToHistory()` would insert a second
    // `TipRecord` for the same race — which double-weights that race in
    // every ScoreboardView strike rate.
    // Fetches the track's records, then matches in code: see
    // `TipRecord.isLogged(for:)` for why the race id alone isn't enough.
    @Query private var trackLogEntries: [TipRecord]
    /// This race's saved record, preferring an exact race-id match.
    private var existingLogEntry: TipRecord? {
        let race = viewModel.race
        return trackLogEntries.first { $0.raceId == race.id }
            ?? trackLogEntries.first { $0.isLogged(for: race) }
    }
    private var didLog: Bool { existingLogEntry != nil }
    /// Shows the "Remove this tip?" confirmation.
    @State private var confirmingRemoval = false
    /// How the runner list is ordered; see `RunnerSortOrder.initial`.
    @State private var sortOrder: RunnerSortOrder

    /// - Parameter race: The race to show.
    init(race: Race) {
        _viewModel = State(initialValue: RaceDetailViewModel(race: race))
        _sortOrder = State(initialValue: RunnerSortOrder.initial(raceIsSettled: race.isSettled, lastChoice: AppPreferences.runnerSortOrder))
        let track = race.track
        _trackLogEntries = Query(filter: #Predicate<TipRecord> { $0.track == track })
    }

    private var race: Race { viewModel.race }

    /// The race screen's cards, top to bottom.
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                raceHeading
                warnings
                tipCard
                if race.isSettled, let summary = viewModel.predictionVsResultSummary {
                    SectionLabel(text: "Prediction vs result")
                    PredictionVsResultView(summary: summary)
                        .padding(14)
                        .card()
                }
                fieldSection
                formComparison
                referenceClass
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("R\(race.raceNumber) \(race.track)")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(removalTitle, isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("Remove Tip", role: .destructive) {
                viewModel.removeTip(existing: existingLogEntry, in: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It's also removed from History, with any result entered for it.")
        }
        .overlay {
            if viewModel.isLoading {
                ProgressView("Loading odds & form…")
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task {
            if let existing = existingLogEntry {
                viewModel.restoreFromExistingRecord(existing)
            }
            await viewModel.load(
                marketProvider: environment.marketProvider,
                formProvider: environment.formProvider,
                fieldProvider: environment.fieldProvider,
                modelContext: modelContext
            )
        }
        .onChange(of: viewModel.friendTipRunnerNumber) { syncRecordToHistory() }
        .onChange(of: viewModel.marketScores) { syncRecordToHistory() }
        .onChange(of: viewModel.formScores) { syncRecordToHistory() }
    }

    // MARK: - Cards

    /// Race name, then time, countdown, distance and class.
    private var raceHeading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(race.name)
                .font(.title3.weight(.bold))
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(infoLine(now: context.date))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoLine(now: Date) -> String {
        var parts = [race.startTime.formatted(date: .omitted, time: .shortened)]
        if race.isSettled {
            parts.append("already run")
        } else if race.startTime > now {
            parts.append("starts \(StartTime.countdown(to: race.startTime, now: now))")
        }
        if race.distanceMetres > 0 { parts.append("\(race.distanceMetres)m") }
        if race.grade != .ungraded { parts.append(race.grade.rawValue) }
        if race.raceType != .unclassified { parts.append(race.raceType.displayName) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var warnings: some View {
        if !viewModel.providerWarnings.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(viewModel.providerWarnings, id: \.self) { warning in
                    // Form being Australian-only is expected, not a fault.
                    let isInfo = warning.message == RaceDetailViewModel.formIsAustralianOnly
                    Label(warning.message, systemImage: isInfo ? "info.circle" : "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(isInfo ? Color.secondary : Color.orange)
                    if let details = warning.details {
                        ErrorDetailsDisclosure(details: details)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .card()
        }
    }

    /// The friend's tip in plain words, or how to set one.
    @ViewBuilder
    private var tipCard: some View {
        if let number = viewModel.friendTipRunnerNumber, let tip = viewModel.runner(number: number) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Friend's tip", systemImage: "star.fill")
                    .font(.footnote.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.tipText)
                Text("\(tip.number). \(tip.name)\(tip.market.map { String(format: " · $%.2f", $0.winOdds) } ?? "")")
                    .font(.headline)
                if let verdict = viewModel.verdictLine {
                    Text(verdict)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if didLog {
                    Label(race.isSettled ? "Logged & settled to History" : "Logged to History", systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.tipBackground, in: RoundedRectangle(cornerRadius: Theme.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Theme.tip.opacity(0.4)))
        } else {
            Label("Tap \u{201C}Set as friend's tip\u{201D} on a runner to log it to History.", systemImage: "star")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .card()
        }
    }

    /// Sort control and one card per runner.
    private var fieldSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(text: race.isSettled ? "Result · \(race.fieldSize) runners" : "Field · \(race.fieldSize) runners")
                Picker("Sort runners", selection: $sortOrder) {
                    ForEach(RunnerSortOrder.options(raceIsSettled: race.isSettled)) { order in
                        Text(order.label).tag(order)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: sortOrder) { _, newOrder in
                    if newOrder != .result { AppPreferences.runnerSortOrder = newOrder }
                }
            }
            ForEach(sortedRunners) { runner in
                RunnerCard(
                    runner: runner,
                    marketScore: viewModel.marketScore(forRunnerNumber: runner.number),
                    formScore: viewModel.formScore(forRunnerNumber: runner.number),
                    isFriendTip: viewModel.friendTipRunnerNumber == runner.number
                ) {
                    if viewModel.friendTipRunnerNumber == runner.number {
                        confirmingRemoval = true
                    } else {
                        viewModel.selectFriendTip(runnerNumber: runner.number)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var formComparison: some View {
        if let comparison = viewModel.formComparisonAgainstTopPick() {
            SectionLabel(text: "Form comparison")
            VStack(alignment: .leading, spacing: 6) {
                Text(comparison.headline)
                    .font(.subheadline.bold())
                ForEach(comparison.reasons, id: \.self) { reason in
                    Text("• \(reason)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .card()
        }
    }

    @ViewBuilder
    private var referenceClass: some View {
        if let baseRate = viewModel.baseRate {
            SectionLabel(text: "Races like this")
            VStack(alignment: .leading, spacing: 4) {
                Text(baseRate.bucketKey.displayName)
                    .font(.subheadline.bold())
                Text("The favourite wins \(percent(baseRate.winRate(forMarketRank: 1))) of the time, the 2nd favourite \(percent(baseRate.winRate(forMarketRank: 2))), from \(baseRate.sampleSize) past races.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .card()
        } else if race.isAustralian {
            Text("No race history for races like this yet. Import it in Settings to see how often favourites win them.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - Helpers

    private var removalTitle: String {
        guard let number = viewModel.friendTipRunnerNumber, let runner = viewModel.runner(number: number) else {
            return "Remove this tip?"
        }
        return "Remove the tip on No. \(runner.number) \(runner.name)?"
    }

    /// Creates, updates or leaves alone this race's History entry.
    private func syncRecordToHistory() {
        viewModel.syncRecord(existing: existingLogEntry, in: modelContext)
    }

    private var sortedRunners: [Runner] {
        sortOrder.sorted(
            race.runners,
            marketRank: { viewModel.marketScore(forRunnerNumber: $0.number)?.marketRank },
            formRank: { viewModel.formScore(forRunnerNumber: $0.number)?.rank }
        )
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }
}

#Preview {
    NavigationStack {
        RaceDetailView(race: MockProviders.sampleMeeting.races[0])
    }
    .environment(AppEnvironment(useMocks: true))
    .modelContainer(PersistenceController.makeInMemoryContainer())
}
