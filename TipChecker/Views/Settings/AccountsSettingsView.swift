// AccountsSettingsView.swift
// TipChecker · Views/Settings
//
// Settings › PuntersEdge key: the key and account email, and the Save
// button. State and actions live in `SettingsModel`.

import SwiftUI

/// The PuntersEdge credentials. Saved to the Keychain only when Save is
/// tapped, and used at once (`reloadProviders`). The key field starts empty
/// and takes a new value only; an empty one keeps what's saved.
struct AccountsSettingsView: View {
    @Environment(\.reloadProviders) private var reloadProviders
    /// Shared with the main Settings page.
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section {
                APIKeyField(placeholder: model.puntersEdgeAPIKeySummary == nil ? "Paste your key" : "Paste a new key to replace it",
                            text: $model.puntersEdgeAPIKey)
                LabeledContent("Saved key", value: model.puntersEdgeAPIKeySummary ?? "None")
                // Security: no autocorrect, so the keyboard doesn't learn the
                // email and offer it as a suggestion in other apps.
                TextField("Account email (optional)", text: $model.puntersEdgeAccountEmail)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
            } footer: {
                Text("Races, odds, form and results all come from PuntersEdge. A free key is enough.")
            }
            saveSection
            Section { KeyGuide() }
        }
        .navigationTitle("PuntersEdge Key")
        .alert("Couldn't save the key", isPresented: $model.showSaveFailedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Some details may not have been saved. Try again. If it keeps failing, restart your device.")
        }
    }

    private var saveSection: some View {
        Section {
            // Saving rebuilds every tab with the new key, which returns the
            // app to the Races tab with live races.
            Button("Save") {
                if model.saveCredentials() { reloadProviders() }
            }
            if let message = model.keyRejectedMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } footer: {
            Text("Leave the key empty to keep the saved one. It's kept only on this device. Saving takes you to the Races tab.")
        }
    }
}
