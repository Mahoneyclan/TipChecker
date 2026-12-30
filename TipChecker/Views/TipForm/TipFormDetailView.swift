// TipFormDetailView.swift
// TipChecker · Views/TipForm
//
// Form detail for one logged tip: comparison with the top form pick,
// career line, past runs and the field's form ranking.

import SwiftUI

/// Full past-performance breakdown for one logged tip: the friend's
/// tipped runner's career stats and individual past runs, plus how the
/// rest of that race's field ranked on Form — the same data and engine
/// `RaceDetailView` uses for a live race, reconstructed from the
/// already-logged `TipRecord` (see `TipFormStubRace`).
struct TipFormDetailView: View {
    /// Shared Tipster state; holds the loaded form for each record.
    var viewModel: TipFormListViewModel
    /// The logged tip shown.
    let record: TipRecord

    private var result: TipFormListViewModel.FriendTipForm? { viewModel.formByRecordId[record.id] }
    private var isLoading: Bool { viewModel.loadingRecordIds.contains(record.id) }
    private var friendRunner: Runner? {
        result?.runners.first { $0.number == record.friendTipRunnerNumber }
    }
    private var friendScore: FormScore? {
        guard let result, let friendRunner else { return nil }
        return result.fieldScores.first { $0.runnerId == friendRunner.id }
    }

    /// Compares the friend's tip against whichever *other* runner is
    /// currently the top Form pick, via the same
    /// `FormComparisonExplainer.explainAgainstTopPick` Race Detail uses, so
    /// "which one has better form" is answered the same way everywhere.
    private var formComparison: FormComparisonExplanation? {
        guard let result, let friendRunner, friendRunner.form?.pastRuns.isEmpty == false else { return nil }
        return FormComparisonExplainer.explainAgainstTopPick(
            tip: friendRunner,
            runners: result.runners,
            scores: result.fieldScores,
            distanceBucket: TipFormStubRace.distanceBucket(from: record.bucketIdentifier)
        )
    }

    /// The detail sections; loads form on first appearance.
    var body: some View {
        List {
            Section("Race") {
                Text("\(record.track) · \(record.raceName)")
                Text(record.raceDate, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Friend's tip") {
                Text("No. \(record.friendTipRunnerNumber) \(record.friendTipRunnerName)")
                    .font(.headline)
                if let friendScore {
                    Text("Form rank #\(friendScore.rank) of \(result?.fieldScores.count ?? 0) runners with form")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if isLoading {
                Section {
                    ProgressView("Loading form…")
                }
            } else if let result {
                if let form = friendRunner?.form, !form.pastRuns.isEmpty {
                    if let comparison = formComparison {
                        Section("Which one has better form") {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(comparison.headline)
                                    .font(.subheadline.bold())
                                ForEach(comparison.reasons, id: \.self) { reason in
                                    Text("• \(reason)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    // PuntersEdge results only reach back about 30 days,
                    // so these "career" stats are really recent form.
                    Section("Last 30 days") {
                        let stats = form.careerStats
                        Text("\(stats.starts) starts · \(stats.wins)-\(stats.seconds)-\(stats.thirds) (1st-2nd-3rd)")
                        Text("Win rate \(percent(stats.winStrikeRate)) · Place rate \(percent(stats.placeStrikeRate))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Section("Past runs") {
                        ForEach(form.pastRuns.sorted { $0.date > $1.date }) { run in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(Ordinal.string(orDash: run.position))
                                        .font(.subheadline.bold())
                                        .foregroundStyle(run.position == 1 ? .green : .primary)
                                    Text(run.raceName)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(run.date, style: .date)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                Text(runDetailLine(run))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    if result.fieldScores.count > 1 {
                        Section {
                            ForEach(result.fieldScores.sorted { $0.rank < $1.rank }, id: \.runnerId) { score in
                                if let runner = result.runners.first(where: { $0.id == score.runnerId }) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack {
                                            Text("#\(score.rank)")
                                                .font(.caption.bold())
                                                .foregroundStyle(.secondary)
                                            Text("No. \(runner.number) \(runner.name)")
                                                .font(.subheadline)
                                            if runner.number == record.friendTipRunnerNumber {
                                                Spacer()
                                                Image(systemName: "star.fill")
                                                    .foregroundStyle(Theme.tip)
                                                    .font(.caption)
                                                    .accessibilityLabel("Friend's tip")
                                            }
                                        }
                                        if let runnerForm = runner.form, !runnerForm.pastRuns.isEmpty {
                                            let line = FormScoreEngine.recentFormLine(runnerForm.pastRuns)
                                            Text("Form: \(formLineText(line)) · Place rate \(percent(runnerForm.careerStats.placeStrikeRate)) (\(runnerForm.careerStats.starts) starts)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(.vertical, 1)
                                }
                            }
                        } header: {
                            Text("Field form ranking")
                        } footer: {
                            Text("Only runners matched to past-performance data appear here. Open the race on the Races tab to see the full field.")
                        }
                    }
                } else {
                    Section {
                        Text(result.warning ?? "No past-performance data found for this race.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Form")
        .task { await viewModel.loadFormIfNeeded(for: record) }
    }

    private func percent(_ value: Double) -> String {
        String(format: "%.0f%%", value * 100)
    }

    private func runDetailLine(_ run: PastRun) -> String {
        var parts = ["\(run.trackName)", run.distanceMetres > 0 ? "\(run.distanceMetres)m" : "distance unknown", "\(run.starters) starters"]
        if let sp = run.startingPrice {
            parts.append("SP $\(String(format: "%.2f", sp))")
        }
        return parts.joined(separator: " · ")
    }

    private func formLineText(_ line: [Int?]) -> String {
        guard !line.isEmpty else { return "—" }
        return line.map { $0.map(String.init) ?? "-" }.joined(separator: "-")
    }
}

#Preview {
    NavigationStack {
        TipFormDetailView(viewModel: TipFormListViewModel(), record: TipRecord(
            raceId: "preview",
            raceName: "Preview Stakes",
            track: "Randwick",
            raceDate: .now,
            bucketIdentifier: "handicapped|medium|mile",
            friendTipRunnerNumber: 1,
            friendTipRunnerName: "Sample Runner",
            marketRankAtTip: 1,
            formRankAtTip: 1
        ))
    }
    .environment(AppEnvironment(useMocks: true))
    .modelContainer(PersistenceController.makeInMemoryContainer())
}
