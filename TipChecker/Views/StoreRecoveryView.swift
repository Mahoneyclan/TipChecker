// StoreRecoveryView.swift
// TipChecker · Views
//
// Shown instead of the tabs when the History database can't be opened.

import SwiftUI

/// Recovery screen for a store that failed to open or migrate: retry, or
/// move the old store to a backup folder and start with an empty one.
struct StoreRecoveryView: View {
    /// Owns the store and performs the retry or reset.
    var loader: StoreLoader
    @State private var showStartFreshConfirmation = false

    /// The explanation, the two actions and the error details.
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Your history couldn't be opened", systemImage: "exclamationmark.triangle")
                        .font(.headline)
                    Text("TipChecker couldn't open its saved tips and history. Try again first. If that doesn't work, start fresh: your old history is moved to a backup folder, not deleted.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button("Try Again") { loader.open() }
                    Button("Start Fresh", role: .destructive) { showStartFreshConfirmation = true }
                }
                if let details = loader.failureDetails {
                    Section {
                        ErrorDetailsDisclosure(details: details)
                    }
                }
            }
            .navigationTitle("TipChecker")
            .alert("Start with empty history?", isPresented: $showStartFreshConfirmation) {
                Button("Start Fresh", role: .destructive) { loader.startFresh() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your current tips and history will be moved to a backup folder on this iPhone and the app will start empty.")
            }
        }
    }
}
