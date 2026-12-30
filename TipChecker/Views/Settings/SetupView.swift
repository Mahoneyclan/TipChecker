// SetupView.swift
// TipChecker · Views/Settings
//
// First-run setup: what the app does, and pasting a free PuntersEdge key.
// Shown once on a new install with no key; also opened from the Races
// tab's sample-data notice.

import SwiftUI

/// Welcome and key entry. "Look around with sample data" closes it without
/// a key; either way it isn't offered again (`AppPreferences.setupDismissed`).
struct SetupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.reloadProviders) private var reloadProviders
    @State private var model = SettingsModel()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    point("star.fill", tint: Theme.tip, "Open a race and mark your friend's tip.")
                    point("chart.bar.fill", tint: .accentColor, "See how the market and past form rate it.")
                    point("checkmark.seal.fill", tint: .accentColor, "Once the race is run, History keeps score.")
                }

                Section {
                    APIKeyField(placeholder: "Paste your key", text: $model.puntersEdgeAPIKey)
                    if let message = model.keyRejectedMessage {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    KeyGuide()
                } header: {
                    Text("PuntersEdge key")
                } footer: {
                    Text("Races, odds, form and results come from PuntersEdge. A free key is enough. It's kept only on this iPhone.")
                }

                Section {
                    Button {
                        if model.saveCredentials() { finish(reload: true) }
                    } label: {
                        Text("Save Key and Start")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .disabled(model.puntersEdgeAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("Look Around with Sample Data") { finish(reload: false) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .listRowBackground(Color.clear)
                } footer: {
                    Text("You can add or change the key later in Settings.")
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Welcome to TipChecker")
            .alert("Couldn't save the key", isPresented: $model.showSaveFailedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Try again. If it keeps failing, restart your iPhone.")
            }
        }
        .interactiveDismissDisabled()
    }

    private func point(_ systemImage: String, tint: Color, _ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(tint)
        }
    }

    private func finish(reload: Bool) {
        AppPreferences.setupDismissed = true
        dismiss()
        if reload { reloadProviders() }
    }
}

#Preview {
    SetupView()
}
