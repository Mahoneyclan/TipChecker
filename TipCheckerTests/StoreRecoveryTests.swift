// StoreRecoveryTests.swift
// TipCheckerTests
//
// Tests for moving an unreadable store aside, using a temporary folder.

import Foundation
import Testing
@testable import TipChecker

/// `PersistenceController.moveStoreAside` keeps the old store files.
struct StoreRecoveryTests {
    @Test func storeAndSideFilesMoveIntoADatedBackupFolder() throws {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appendingPathComponent("StoreRecoveryTests-\(UUID().uuidString)")
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: folder) }
        let store = folder.appendingPathComponent("default.store")
        for suffix in ["", "-wal", "-shm"] {
            try Data("x".utf8).write(to: URL(fileURLWithPath: store.path + suffix))
        }

        let backup = try PersistenceController.moveStoreAside(storeURL: store, date: Date(timeIntervalSince1970: 0))

        #expect(backup.lastPathComponent == "StoreBackup-19700101-100000") // Sydney is UTC+10 at the epoch
        for name in ["default.store", "default.store-wal", "default.store-shm"] {
            #expect(fileManager.fileExists(atPath: backup.appendingPathComponent(name).path))
            #expect(!fileManager.fileExists(atPath: folder.appendingPathComponent(name).path))
        }
    }

    @Test func missingSideFilesAreSkipped() throws {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appendingPathComponent("StoreRecoveryTests-\(UUID().uuidString)")
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: folder) }
        let store = folder.appendingPathComponent("default.store")
        try Data("x".utf8).write(to: store)

        let backup = try PersistenceController.moveStoreAside(storeURL: store)

        #expect(fileManager.fileExists(atPath: backup.appendingPathComponent("default.store").path))
    }

    @Test func aFailedMoveLeavesTheStoreWhereItWas() throws {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appendingPathComponent("StoreRecoveryTests-\(UUID().uuidString)")
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: folder) }
        let store = folder.appendingPathComponent("default.store")
        for suffix in ["", "-wal"] {
            try Data("x".utf8).write(to: URL(fileURLWithPath: store.path + suffix))
        }
        // A file already in the backup folder makes the second move fail.
        let date = Date(timeIntervalSince1970: 0)
        let backup = folder.appendingPathComponent("StoreBackup-19700101-100000")
        try fileManager.createDirectory(at: backup, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: backup.appendingPathComponent("default.store-wal"))

        #expect(throws: (any Error).self) { try PersistenceController.moveStoreAside(storeURL: store, date: date) }

        #expect(fileManager.fileExists(atPath: store.path))
        #expect(fileManager.fileExists(atPath: store.path + "-wal"))
        #expect(!fileManager.fileExists(atPath: backup.appendingPathComponent("default.store").path))
    }

    @Test func deleteStoreBackupsRemovesOnlyBackupFolders() throws {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appendingPathComponent("StoreRecoveryTests-\(UUID().uuidString)")
        try fileManager.createDirectory(at: folder.appendingPathComponent("StoreBackup-1"), withIntermediateDirectories: true)
        try fileManager.createDirectory(at: folder.appendingPathComponent("StoreBackup-2"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: folder.appendingPathComponent("default.store"))
        defer { try? fileManager.removeItem(at: folder) }

        try PersistenceController.deleteStoreBackups(in: folder)

        let remaining = try fileManager.contentsOfDirectory(atPath: folder.path)
        #expect(remaining == ["default.store"])
    }
}
