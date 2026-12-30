// TipCheckerApp.swift
// TipChecker · App
//
// App entry point: builds the provider environment, opens the SwiftData
// store, and shows the tab view (or the recovery screen), plus first-run
// setup when no PuntersEdge key is saved.

import SwiftUI
import SwiftData

/// The app. Credentials are entered in setup or Settings and read from the
/// Keychain.
@main
struct TipCheckerApp: App {
    @State private var environment = AppEnvironment.bootstrap()
    /// Opens the store (in memory under tests); holds the error if it fails.
    @State private var store = StoreLoader()
    @State private var showingSetup = false
    /// The optional "Shout me a coffee" purchases.
    @State private var coffeeStore = CoffeeStore.forThisLaunch()

    /// The single window: the tabs with providers and store injected, or the
    /// recovery screen if the store couldn't be opened.
    var body: some Scene {
        WindowGroup {
            if let container = store.container {
                RootView()
                    // A new environment (key saved or deleted) rebuilds every
                    // tab, so no screen keeps the old providers.
                    .id(ObjectIdentifier(environment))
                    .environment(environment)
                    .environment(\.reloadProviders, AppAction { environment = AppEnvironment.forCurrentCredentials() })
                    .environment(\.openSetup, AppAction { showingSetup = true })
                    .environment(coffeeStore)
                    .modelContainer(container)
                    .task { await coffeeStore.load() }
                    .sheet(isPresented: $showingSetup) {
                        SetupView()
                            .environment(\.reloadProviders, AppAction { environment = AppEnvironment.forCurrentCredentials() })
                    }
                    .task {
                        // Offered once to a new install without a key; never
                        // under tests, which always run on sample data.
                        if environment.isUsingMockData && !AppEnvironment.usesIsolatedTestData && !AppPreferences.setupDismissed {
                            showingSetup = true
                        }
                    }
            } else {
                StoreRecoveryView(loader: store)
            }
        }
    }
}
