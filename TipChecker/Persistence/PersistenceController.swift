// PersistenceController.swift
// TipChecker · Persistence
//
// SwiftData schema versions, migration plan and container factory.

import Foundation
import SwiftData

/// Every schema change adds a new `VersionedSchema` and a stage in
/// `TipCheckerMigrationPlan`, rather than relying on SwiftData's
/// automatic migration to silently do the right thing on every future
/// app upgrade — an incompatible change with no explicit plan can fail
/// `ModelContainer` creation on launch, which is exactly the "lost my
/// history after upgrading" failure mode to avoid. Earlier versions are
/// frozen copies (see `TipCheckerSchemaV1`); only the latest version
/// points at the live model classes.
///
/// V2 (frozen in `TipCheckerSchemaV2.swift`): `TipRecord.finishingPosition`
/// and `.fieldSizeAtJump`, both optional, so V1 records migrate with no
/// place result.
///
/// V3 (frozen in `TipCheckerSchemaV3.swift`): `TipRecord.tipScratched`,
/// defaulting to false, so V2 records migrate as "not scratched".
///
/// V4 (frozen in `TipCheckerSchemaV4.swift`): the tip's odds and their
/// source, the favourites' results and where the result came from; `trifectaRunnerNumbers` removed (the
/// trifecta feature was dropped, owner's decision 2026-11-01).
///
/// V5: `TipRecord.raceNumber` and `.marketFromStartingPrice`, optional or
/// defaulted, so V4 records migrate with "unknown" and "captured before
/// the jump" (the only kind they could have).
enum TipCheckerSchemaV5: VersionedSchema {
    /// Version 5.0.0 — the schema current builds write.
    static let versionIdentifier = Schema.Version(5, 0, 0)
    /// The live model classes.
    static var models: [any PersistentModel.Type] {
        [TipRecord.self, HistoricalRaceResult.self]
    }
}

/// `.lightweight` for additive changes, `.custom` for anything that
/// needs to transform existing data.
enum TipCheckerMigrationPlan: SchemaMigrationPlan {
    /// Every schema version, oldest first.
    static var schemas: [any VersionedSchema.Type] {
        [TipCheckerSchemaV1.self, TipCheckerSchemaV2.self, TipCheckerSchemaV3.self, TipCheckerSchemaV4.self, TipCheckerSchemaV5.self]
    }
    /// Every stage is lightweight: each version only adds fields that are
    /// optional or have a default.
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: TipCheckerSchemaV1.self, toVersion: TipCheckerSchemaV2.self),
            .lightweight(fromVersion: TipCheckerSchemaV2.self, toVersion: TipCheckerSchemaV3.self),
            .lightweight(fromVersion: TipCheckerSchemaV3.self, toVersion: TipCheckerSchemaV4.self),
            .lightweight(fromVersion: TipCheckerSchemaV4.self, toVersion: TipCheckerSchemaV5.self),
        ]
    }
}

/// On-device SwiftData stack — no CloudKit, no sync, single device by
/// design (per spec: tip/result history stays local to this phone).
enum PersistenceController {
    /// The current schema, used by both container factories.
    static let schema = Schema(versionedSchema: TipCheckerSchemaV5.self)

    // No explicit `url:` — SwiftData's default location (Application
    // Support, not Caches) is already stable across ordinary app
    // upgrades; changing it now would just orphan already-persisted
    // history for no benefit, since the actual upgrade risk was
    // always schema migration, not storage location.
    private static var diskConfiguration: ModelConfiguration {
        ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
    }

    /// Where the on-disk store lives (SwiftData's default, `default.store`
    /// in Application Support).
    static var storeURL: URL { diskConfiguration.url }

    /// Opens (and if needed migrates) the on-disk store.
    ///
    /// - Returns: The app's model container.
    /// - Throws: The SwiftData error if the store can't be opened or migrated;
    ///   `StoreLoader` then shows the recovery screen instead of crashing.
    static func makeContainer() throws -> ModelContainer {
        try ModelContainer(for: schema, migrationPlan: TipCheckerMigrationPlan.self, configurations: [diskConfiguration])
    }

    /// Moves the store and its SQLite side files (`-wal`, `-shm`) into a new
    /// dated folder next to it, so a fresh store can be created without
    /// destroying the old one (it can still be recovered by hand later).
    ///
    /// All or nothing: if any file can't be moved, files already moved are
    /// put back and the empty backup folder removed, so the store is never
    /// left split between two places.
    ///
    /// - Parameters:
    ///   - storeURL: The store file; defaults to `storeURL`. Injectable for tests.
    ///   - date: Used for the folder name `StoreBackup-yyyyMMdd-HHmmss`.
    /// - Returns: The backup folder.
    /// - Throws: A `FileManager` error if the folder can't be created or a file can't be moved.
    @discardableResult
    static func moveStoreAside(storeURL: URL = storeURL, date: Date = .now) throws -> URL {
        let fileManager = FileManager.default
        let formatter = AUCalendar.dayFormatter("yyyyMMdd-HHmmss")
        let backup = storeURL.deletingLastPathComponent()
            .appendingPathComponent("StoreBackup-\(formatter.string(from: date))", isDirectory: true)
        try fileManager.createDirectory(at: backup, withIntermediateDirectories: true)
        var moved: [(from: URL, to: URL)] = []
        do {
            for suffix in ["", "-wal", "-shm"] {
                let file = URL(fileURLWithPath: storeURL.path + suffix)
                guard fileManager.fileExists(atPath: file.path) else { continue }
                let destination = backup.appendingPathComponent(file.lastPathComponent)
                try fileManager.moveItem(at: file, to: destination)
                moved.append((file, destination))
            }
        } catch {
            for move in moved.reversed() {
                try? fileManager.moveItem(at: move.to, to: move.from)
            }
            if (try? fileManager.contentsOfDirectory(atPath: backup.path))?.isEmpty == true {
                try? fileManager.removeItem(at: backup)
            }
            throw error
        }
        return backup
    }

    /// Deletes every `StoreBackup-*` folder made by `moveStoreAside`, for
    /// "Delete all my data" (the backups hold old tips too).
    ///
    /// - Parameter folder: Where backups live; defaults to the store's folder.
    ///   Injectable for tests.
    /// - Throws: A `FileManager` error if a backup couldn't be deleted.
    static func deleteStoreBackups(in folder: URL = storeURL.deletingLastPathComponent()) throws {
        let fileManager = FileManager.default
        guard let contents = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for url in contents where url.lastPathComponent.hasPrefix("StoreBackup-") {
            try fileManager.removeItem(at: url)
        }
    }

    /// A throwaway in-memory container for SwiftUI previews, unit tests and
    /// UI tests run with `-useMockData` (see `StoreLoader`). No migration plan,
    /// since nothing is ever read back from disk.
    ///
    /// - Returns: An empty in-memory container.
    static func makeInMemoryContainer() -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Failed to create in-memory ModelContainer: \(error)")
        }
    }
}
