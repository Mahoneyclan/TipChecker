// AppActions.swift
// TipChecker · App
//
// App-wide actions screens can call through the SwiftUI environment:
// reloading the providers after the key changes, and opening setup.

import SwiftUI

/// An action a screen can call like a function, e.g. `reloadProviders()`.
/// A struct rather than a bare closure, so SwiftUI can store it in the
/// environment without a warning.
struct AppAction {
    let run: @MainActor () -> Void

    @MainActor func callAsFunction() { run() }
}

extension EnvironmentValues {
    /// Rebuilds `AppEnvironment` from the saved key, so a new key (or none,
    /// after Delete All) takes effect at once. Every tab restarts on the
    /// Races tab.
    @Entry var reloadProviders = AppAction {}
    /// Opens the PuntersEdge key setup screen.
    @Entry var openSetup = AppAction {}
}
