// RaceHistorySettingsView.swift
// TipChecker · Views/Settings
//
// Settings › Race history: Auto-Import of recent results, which asks first
// because it spends PuntersEdge credits.

import SwiftUI
import SwiftData

/// How many past races are stored, and the Auto-Import button.
struct RaceHistorySettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    /// Shared with the main Settings page.
    let model: SettingsModel
    @State private var showAutoImportConfirmation = false

    /// The import form.
    var body: some View {
        Form {
            Section {
                LabeledContent("Imported races", value: "\(model.importedRaceCount)")
                Button {
                    showAutoImportConfirmation = true
                } label: {
                    if model.isAutoImporting {
                        Label(model.autoImportProgress ?? "Importing…", systemImage: "arrow.triangle.2.circlepath")
                    } else {
                        Label("Auto-Import Recent Results", systemImage: "arrow.down.circle")
                    }
                }
                .disabled(model.isAutoImporting)
                if let summary = model.autoImportSummary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Gets results from the last \(SettingsModel.autoImportDays) days at your tracks. The app uses them to see how often favourites win in similar races.")
            }
        }
        .navigationTitle("Race History")
        .confirmationDialog(
            "Import results from the last \(SettingsModel.autoImportDays) days? This uses up to \(SettingsModel.autoImportMaximumCredits) PuntersEdge credits. Days already saved are free.",
            isPresented: $showAutoImportConfirmation,
            titleVisibility: .visible
        ) {
            Button("Import") {
                Task { await model.runAutoImport(provider: environment.calendarProvider, into: modelContext) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
