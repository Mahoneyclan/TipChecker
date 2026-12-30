// RootView.swift
// TipChecker · Views
//
// The four-tab shell: Races, History, Tipster and Settings.

import SwiftData
import SwiftUI

/// Standard adaptive TabView — stack-based navigation per tab, sized by
/// SwiftUI's default size-class behaviour. On iPad this gets a sidebar-
/// style tab bar for free; no bespoke multi-pane layout is built here,
/// per the "iPhone-primary, standard adaptive SwiftUI" requirement.
struct RootView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    /// The tabs, each with its own navigation stack. Opening the app, or
    /// bringing it back to the front, tops up tipped races that haven't run
    /// (`TippedRaceRefresher`; at most every 15 minutes).
    var body: some View {
        TabView {
            NavigationStack {
                RaceSelectorView()
            }
            .tabItem { Label("Races", systemImage: "flag.checkered") }

            NavigationStack {
                HistoryLogView()
            }
            .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }

            NavigationStack {
                TipFormListView()
            }
            .tabItem { Label("Tipster", systemImage: "chart.bar.doc.horizontal") }

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .task { await refreshTippedRaces() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await refreshTippedRaces() }
            }
        }
    }

    private func refreshTippedRaces() async {
        guard let summary = await TippedRaceRefresher.refreshUpcoming(environment: environment, into: modelContext) else { return }
        environment.upcomingTipsProblem = summary.problem.map { "Couldn't collect odds or form for every upcoming tip: \($0)" }
    }
}

#Preview {
    RootView()
        .environment(AppEnvironment(useMocks: true))
        .modelContainer(PersistenceController.makeInMemoryContainer())
}
