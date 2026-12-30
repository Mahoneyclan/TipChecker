// StoreLoader.swift
// TipChecker · Persistence
//
// Opens the SwiftData store at launch and, if that fails, keeps the error
// so the app can show a recovery screen instead of crashing.

import Foundation
import Observation
import SwiftData

/// Opens the app's store and handles recovery from a store that won't open.
/// Main-actor isolated: its state drives the root view.
@MainActor
@Observable
final class StoreLoader {
    /// The open container; nil while the store can't be opened.
    private(set) var container: ModelContainer?
    /// Technical description of the last failure, for the "Details" disclosure.
    private(set) var failureDetails: String?

    /// Opens the store immediately. Unit and UI tests get an empty in-memory
    /// store so they never touch saved history.
    init() {
        if AppEnvironment.usesIsolatedTestData {
            container = PersistenceController.makeInMemoryContainer()
        } else {
            open()
        }
    }

    /// Tries to open (and migrate) the on-disk store again.
    func open() {
        do {
            container = try PersistenceController.makeContainer()
            failureDetails = nil
        } catch {
            container = nil
            failureDetails = String(String(describing: error).prefix(NetworkError.maxDetailsLength))
        }
    }

    /// Moves the unreadable store into a backup folder, then opens a new,
    /// empty one. If the move fails, the failure is shown and nothing is lost.
    func startFresh() {
        do {
            try PersistenceController.moveStoreAside()
            open()
        } catch {
            failureDetails = String(String(describing: error).prefix(NetworkError.maxDetailsLength))
        }
    }
}
