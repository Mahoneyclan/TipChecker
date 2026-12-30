// AdvancedSettingsView.swift
// TipChecker · Views/Settings
//
// Settings › Advanced: rarely needed tools, currently clearing the saved
// past results.

import SwiftUI

/// Clearing saved past results, which asks first because viewing those
/// dates again costs PuntersEdge credits.
struct AdvancedSettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    /// Shared with the main Settings page.
    let model: SettingsModel
    @State private var showClearCacheConfirmation = false

    /// The advanced form.
    var body: some View {
        Form {
            Section {
                Button("Clear Results Cache", role: .destructive) {
                    showClearCacheConfirmation = true
                }
                .disabled(environment.resultsCacheClearing == nil || model.isClearingResultsCache)
                if let summary = model.clearResultsCacheSummary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Results cache")
            } footer: {
                // Why it exists: a day PuntersEdge had only partly published
                // when first fetched is saved as it was (see ResultsDiskCache).
                Text("Past results are saved so you never pay for them twice. Clear them only if a past date looks wrong or incomplete.")
            }
        }
        .navigationTitle("Advanced")
        .confirmationDialog(
            "Clear saved results for every past date? Viewing those dates again uses PuntersEdge credits.",
            isPresented: $showClearCacheConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear Results Cache", role: .destructive) {
                Task { await model.clearResultsCache(using: environment.resultsCacheClearing) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
