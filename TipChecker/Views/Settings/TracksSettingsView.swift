// TracksSettingsView.swift
// TipChecker · Views/Settings
//
// Settings › Tracks: which Australian tracks the Races list and Auto-Import use.

import SwiftUI

/// One switch per selectable track; each change is saved straight away.
struct TracksSettingsView: View {
    /// Shared with the main Settings page.
    let model: SettingsModel

    /// The track switches.
    var body: some View {
        Form {
            Section {
                Toggle("All", isOn: Binding(
                    get: { model.showAllTracks },
                    set: { model.setShowAllTracks($0) }
                ))
            } footer: {
                Text("Shows every Australian course that races, country tracks included. Race history still imports from the tracks chosen below, because country markets are too thin for reliable favourite win rates.")
            }
            Section {
                ForEach(AppPreferences.selectableTracks, id: \.self) { track in
                    Toggle(track, isOn: Binding(
                        get: { model.trackWhitelist.contains(track) },
                        set: { model.setTrack(track, isOn: $0) }
                    ))
                    // Kept (not cleared) while "All" is on, so switching it
                    // off brings back the owner's own choice.
                    .disabled(model.showAllTracks)
                }
            } footer: {
                // Why major tracks by default: their betting markets are deep
                // enough for the favourite-win rates to mean something.
                Text("The Races list and Auto-Import show only these tracks. The big city tracks are on to start, because their betting markets are the most reliable.")
            }
        }
        .navigationTitle("Tracks")
    }
}
