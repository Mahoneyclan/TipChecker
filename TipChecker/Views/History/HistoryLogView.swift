// HistoryLogView.swift
// TipChecker · Views/History
//
// The History tab: the scoreboard card, filter buttons and every logged tip
// grouped by day. Opening it auto-settles tips whose races have been run;
// tapping a row (or "Enter result") opens Settle Result.

import SwiftUI
import SwiftData

/// The History tab, laid out as the approved redesign (docs/DECISIONS.md,
/// 2026-11-08). The rules are in `HistoryList`.
struct HistoryLogView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TipRecord.raceDate, order: .reverse) private var records: [TipRecord]
    @State private var settlingRecord: TipRecord?
    @State private var autoSettleSummary: String?
    @State private var filter: HistoryFilter = .all

    var body: some View {
        let now = Date.now
        let groups = HistoryList.groups(records, filter: filter, now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let problem = environment.upcomingTipsProblem {
                    notice(problem, systemImage: "exclamationmark.triangle", tint: .orange)
                }
                if let autoSettleSummary {
                    notice(autoSettleSummary, systemImage: "checkmark.circle", tint: .secondary)
                }

                if records.isEmpty {
                    ContentUnavailableView(
                        "No tips logged yet",
                        systemImage: "star",
                        description: Text("Open a race on the Races tab and tap \u{201C}Set as friend's tip\u{201D}. It's saved here automatically.")
                    )
                    .padding(.top, 40)
                } else {
                    ScoreboardView(records: records)
                    HistoryFilterBar(selection: $filter, counts: Dictionary(uniqueKeysWithValues: HistoryFilter.allCases.map {
                        ($0, HistoryList.count(records, filter: $0, now: now))
                    }))

                    if groups.isEmpty {
                        Text(filter == .needsResult ? "Every race that's been run has a result." : "No tips on races still to come.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .card()
                    }
                    ForEach(groups) { group in
                        SectionLabel(text: group.title)
                        VStack(spacing: 0) {
                            ForEach(group.records) { record in
                                if record.id != group.records.first?.id { Divider().padding(.leading, 14) }
                                Button {
                                    settlingRecord = record
                                } label: {
                                    HistoryRow(record: record) { settlingRecord = record }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .card()
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("History")
        .sheet(item: $settlingRecord) { record in
            SettleResultView(record: record)
        }
        // Passive, not a button to remember to press: a tip logged before
        // its race runs otherwise only gets its result if it's typed in or
        // that race is reopened. Cheap in practice: most days' results are
        // already in the disk cache from browsing, so this rarely costs a
        // fresh network call.
        .task { await autoSettleOutstanding() }
    }

    private func notice(_ text: String, systemImage: String, tint: Color) -> some View {
        Label(text, systemImage: systemImage)
            .font(.footnote)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .card()
    }

    private func autoSettleOutstanding() async {
        let summary = await TipRecordSettlementService.settleOutstanding(
            provider: environment.calendarProvider,
            into: modelContext
        )
        if let saveError = summary.saveError {
            autoSettleSummary = "Found results for some tips but couldn't save them. They'll be tried again next time. (\(saveError.localizedDescription))"
        } else if summary.recordsSettled > 0 {
            autoSettleSummary = "Found results for \(summary.recordsSettled) of \(summary.tipsChecked) tip\(summary.tipsChecked == 1 ? "" : "s") waiting on one."
        }
    }
}

#Preview {
    NavigationStack {
        HistoryLogView()
    }
    .environment(AppEnvironment(useMocks: true))
    .modelContainer(PersistenceController.makeInMemoryContainer())
}
