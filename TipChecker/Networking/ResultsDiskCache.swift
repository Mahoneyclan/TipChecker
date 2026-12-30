// ResultsDiskCache.swift
// TipChecker · Networking
//
// Permanent on-disk cache of settled race days, so each past day is
// paid for (in PuntersEdge credits) only once.

import Foundation

/// On-disk cache of one calendar day's settled races, keyed by date
/// (yyyy-MM-dd). A settled race's result never changes once published,
/// so once a day is fetched it's cached permanently across app
/// launches. Why: the 30-day Form scan and the 14-day auto-import both
/// hit `/v1/racing/results` day by day (it can't filter by horse or
/// race), and every request costs a credit from a monthly allowance, so
/// paying for each day once is the only real lever on repeat cost.
///
/// Accepted trade-off: a day fetched while still partly published (see
/// `PEResultRace`) is cached in that incomplete shape and not refreshed
/// automatically. Empty days are never cached (see `write`); "Clear
/// results cache" in Settings (`clearAll()`) re-fetches by hand.
actor ResultsDiskCache {
    private let directory: URL

    /// Creates the cache folder if needed. If it can't be created, reads and
    /// writes simply miss.
    ///
    /// - Parameter directory: The folder to use; nil (the app's default) means
    ///   `Application Support/PuntersEdgeResultsCache`. Tests pass a temporary folder.
    init(directory: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.directory = directory ?? base.appendingPathComponent("PuntersEdgeResultsCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    /// Returns the cached races for a day, if present and decodable.
    ///
    /// - Parameter dateKey: Sydney date as `yyyy-MM-dd`, plus the countries
    ///   when not Australia alone (`PuntersEdgeClient.cacheKey`); also the file name.
    /// - Returns: The cached races, or nil on a miss or unreadable file.
    func read(dateKey: String) -> [Race]? {
        let url = directory.appendingPathComponent("\(dateKey).json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode([Race].self, from: data)
    }

    /// Saves a day's races, overwriting any existing file. Failures are ignored
    /// (the day is simply fetched again next time).
    ///
    /// - Parameters:
    ///   - dateKey: As for `read(dateKey:)`.
    ///   - races: The day's settled races; an empty array is not written.
    func write(dateKey: String, races: [Race]) {
        // A day with nothing in it yet must never be cached permanently
        // — PuntersEdge's feed can still be mid-publish, and there's no
        // other way to tell "genuinely no racing" from "not loaded yet".
        guard !races.isEmpty else { return }
        let url = directory.appendingPathComponent("\(dateKey).json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(races) else { return }
        // Security: explicit protection class (iOS's default, stated so it
        // can't silently change): unreadable until the first unlock after a
        // restart. Deliberately *not* excluded from backups — it's public
        // race data, and restoring without it would re-spend PuntersEdge
        // credits re-fetching every cached day.
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Deletes every cached day. The next fetch for any date re-bills
    /// PuntersEdge credits, so this is a manual, deliberate action from
    /// Settings — not something to call automatically.
    ///
    /// - Throws: The `FileManager` error if a cached day couldn't be deleted,
    ///   so callers never report a clear that didn't happen. A missing
    ///   folder counts as already clear.
    func clearAll() throws {
        guard let contents = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for url in contents {
            try FileManager.default.removeItem(at: url)
        }
    }
}
