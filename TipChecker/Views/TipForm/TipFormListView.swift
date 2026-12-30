// TipFormListView.swift
// TipChecker · Views/TipForm
//
// The Tipster tab: every logged tip, each opening its form detail.

import SwiftUI
import SwiftData

/// A dedicated tab for browsing the actual past-performance form behind
/// every tip your friend has given — separate from History, which only
/// shows the form *rank* captured at tip time, not the form itself.
struct TipFormListView: View {
    @Environment(AppEnvironment.self) private var environment
    @Query(sort: \TipRecord.raceDate, order: .reverse) private var records: [TipRecord]
    @State private var viewModel = TipFormListViewModel()

    /// The list of logged tips, newest first.
    var body: some View {
        List {
            if records.isEmpty {
                ContentUnavailableView(
                    "No tips logged yet",
                    systemImage: "star",
                    description: Text("Open a race on the Races tab and tap \u{201C}Set as friend's tip\u{201D}. It's saved here automatically.")
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(records) { record in
                    NavigationLink {
                        TipFormDetailView(viewModel: viewModel, record: record)
                    } label: {
                        TipFormRow(record: record)
                    }
                }
            }
        }
        .navigationTitle("Tipster")
        .task { viewModel.configure(formProvider: environment.formProvider) }
    }
}

private struct TipFormRow: View {
    let record: TipRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("No. \(record.friendTipRunnerNumber) \(record.friendTipRunnerName)")
                .font(.headline)
            Text("\(record.track) · \(record.raceName)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(record.raceDate, style: .date)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    NavigationStack {
        TipFormListView()
    }
    .environment(AppEnvironment(useMocks: true))
    .modelContainer(PersistenceController.makeInMemoryContainer())
}
