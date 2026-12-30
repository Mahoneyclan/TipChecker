// SettingsView.swift
// TipChecker · Views/Settings
//
// The Settings tab's main page: the PuntersEdge key, credits and the daily
// limit, links to Tracks, Race History and Advanced, the optional coffees, Help and
// Contact, and Delete All My Data. State and actions live in `SettingsModel`, shared with those pages.

import SwiftUI
import SwiftData

/// The Settings tab. Kept to one screen: what's checked often (credits) is
/// here, everything else is one tap away.
struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @State private var model = SettingsModel()
    @Environment(\.reloadProviders) private var reloadProviders
    @Environment(\.openSetup) private var openSetup
    @State private var showDeleteAllConfirmation = false

    /// The public support page (email and privacy policy); https only.
    private static let supportURL = URL(string: "https://github.com/Mahoneyclan/TipChecker")

    /// The main settings page.
    var body: some View {
        Form {
            dataSourceSection
            if !environment.isUsingMockData { creditsSection }
            Section {
                NavigationLink { TracksSettingsView(model: model) } label: {
                    LabeledContent("Tracks", value: model.showAllTracks ? "All" : "\(model.trackWhitelist.count) selected")
                }
                NavigationLink { RaceHistorySettingsView(model: model) } label: {
                    LabeledContent("Race History", value: "\(model.importedRaceCount) races")
                }
                NavigationLink("Advanced") { AdvancedSettingsView(model: model) }
            }
            CoffeeSection()
            helpSection
            dataSection
        }
        .navigationTitle("Settings")
        .onAppear { model.refresh(in: modelContext) }
        .alert("Delete all your data?", isPresented: $showDeleteAllConfirmation) {
            Button("Delete Everything", role: .destructive) {
                Task {
                    await model.deleteAllData(context: modelContext, clearing: environment.resultsCacheClearing)
                    // Back to sample data and the setup screen, as on a new install.
                    reloadProviders()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes every logged tip and result, the imported history, cached results (re-fetching costs PuntersEdge credits), your saved PuntersEdge credentials, and your settings. It can't be undone.")
        }
    }

    // MARK: - Sections

    /// Where races come from: live with a saved key, else sample data with a
    /// way to add one.
    private var dataSourceSection: some View {
        Section {
            NavigationLink { AccountsSettingsView(model: model) } label: {
                LabeledContent("PuntersEdge key", value: model.puntersEdgeAPIKeySummary == nil ? "None" : "Saved")
            }
            if environment.isUsingMockData {
                Button("Set Up PuntersEdge", action: { openSetup() })
            }
        } header: {
            Text("Live races")
        } footer: {
            Text(environment.isUsingMockData
                 ? "No key saved, so the app shows sample races."
                 : "Races, odds, form and results come from PuntersEdge.")
        }
    }

    private var creditsSection: some View {
        Section {
            if let creditsRemaining = model.creditsRemaining {
                LabeledContent("Credits remaining", value: "\(creditsRemaining)")
            }
            LabeledContent("Used today", value: "\(model.creditsUsedToday) of \(model.dailyLimit)")
            Stepper(
                "Daily limit: \(model.dailyLimit)",
                value: Binding(get: { model.dailyLimit }, set: { model.setDailyLimit($0) }),
                in: PuntersEdgeDailyLimit.allowedRange,
                step: PuntersEdgeDailyLimit.step
            )
        } header: {
            Text("PuntersEdge credits")
        } footer: {
            Text("Each look-up uses 1 to 3 credits. The app stops for the day at your limit; 50 a day fits the free plan's \(PuntersEdgeCredits.freePlanMonthly.formatted()) a month.")
        }
    }

    /// "1.0 (7)": the version and build, for support emails.
    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    private var helpSection: some View {
        Section {
            if let supportURL = Self.supportURL {
                Link("Help and Contact", destination: supportURL)
            }
            LabeledContent("Version", value: Self.appVersion)
        } footer: {
            Text("Opens the support page in Safari, with my email address and the privacy policy.")
        }
    }

    private var dataSection: some View {
        Section {
            Button("Delete All My Data", role: .destructive) {
                showDeleteAllConfirmation = true
            }
            if let summary = model.deleteAllSummary {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("Removes everything this app stores on this device. It can't be undone.")
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .environment(AppEnvironment(useMocks: true))
    .environment(CoffeeStore(shop: ClosedCoffeeShop()))
    .modelContainer(PersistenceController.makeInMemoryContainer())
}
