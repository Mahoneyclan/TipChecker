// PuntersEdgeDailyLimitTests.swift
// TipCheckerTests
//
// The daily credit limit: counting, the Sydney-midnight reset, refusing at
// the limit without touching the network, and saved days staying free.

import Foundation
import Testing
@testable import TipChecker

/// Tests for `PuntersEdgeDailyLimit` and `PuntersEdgeUsageMeter`.
struct PuntersEdgeDailyLimitTests {
    /// 23:30 Sydney on 2026-10-30 (AEDT, UTC+11).
    private let lateEvening = Date(timeIntervalSince1970: 1_793_363_400)
    /// 00:30 Sydney on 2026-10-31, an hour later.
    private var justAfterMidnight: Date { lateEvening.addingTimeInterval(3_600) }

    @Test func theCountResetsAtSydneyMidnight() {
        #expect(PuntersEdgeDailyLimit.dayKey(for: lateEvening) == "2026-10-30")
        #expect(PuntersEdgeDailyLimit.dayKey(for: justAfterMidnight) == "2026-10-31")
        let usage = PuntersEdgeDailyUsage(day: "2026-10-30", count: 42)
        #expect(PuntersEdgeDailyLimit.usedToday(usage, now: lateEvening) == 42)
        #expect(PuntersEdgeDailyLimit.usedToday(usage, now: justAfterMidnight) == 0)
    }

    @Test(arguments: [(0, 50), (50, 50), (100, 100), (900, 500)])
    func aSavedLimitIsKeptInRange(saved: Int, enforced: Int) {
        #expect(PuntersEdgeDailyLimit.clamped(saved) == enforced)
    }

    @Test func creditsAreCountedUntilTheLimitThenRefused() throws {
        let usage = UsageBox(limit: 50)
        for _ in 1...16 { try usage.meter.spend(3, now: lateEvening) }
        #expect(usage.value?.count == 48)

        #expect(throws: NetworkError.self) { try usage.meter.spend(3, now: lateEvening) } // would make 51
        #expect(usage.value?.count == 48) // a refused request isn't counted
        try usage.meter.spend(2, now: lateEvening) // exactly 50 is allowed
        #expect(usage.value?.count == 50)

        try usage.meter.spend(1, now: justAfterMidnight) // a new day starts again
        #expect(usage.value == PuntersEdgeDailyUsage(day: "2026-10-31", count: 1))
    }

    /// PuntersEdge's published prices (2026-12-26).
    @Test(arguments: [("events", 1), ("results", 2), ("acceptances", 2), ("best-odds", 3), ("form", 3)])
    func eachLookUpCostsItsPublishedPrice(name: String, credits: Int) {
        #expect(PuntersEdgeCredits.cost(ofPath: "/v1/racing/\(name)") == credits)
    }

    @Test func theStartingLimitFitsTheFreePlan() {
        #expect(PuntersEdgeDailyLimit.defaultLimit * 30 <= PuntersEdgeCredits.freePlanMonthly)
    }

    @Test func atTheLimitTheClientSendsNothingAndSaysWhy() async throws {
        let usage = UsageBox(limit: 50)
        usage.store(PuntersEdgeDailyUsage(day: PuntersEdgeDailyLimit.dayKey(for: .now), count: 50))
        let recorder = RequestRecorder()
        let session = StubURLProtocol.makeSession { request in
            recorder.append(request)
            return StubURLProtocol.respond(to: request, data: Data("[]".utf8))
        }
        let client = PuntersEdgeClient(
            session: session,
            diskCache: ResultsDiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)")),
            apiKey: { "TEST-KEY" }, recordCreditsRemaining: { _ in },
            usageMeter: usage.meter, now: { .now }
        )

        let error = await #expect(throws: NetworkError.self) {
            try await client.meetings(on: Date.now.addingTimeInterval(-3 * 86_400))
        }
        #expect(recorder.requests.isEmpty)
        let message = try #require(error?.errorDescription)
        #expect(message.contains("limit of 50"))
        #expect(message.contains("Settings"))
    }

    @Test func aDayAlreadySavedCostsNothing() async throws {
        let usage = UsageBox()
        let past = Date.now.addingTimeInterval(-3 * 86_400)
        let session = StubURLProtocol.makeSession { request in
            let race = #"[{"race_id":"r1","venue":"Randwick","venue_id":"randwick","race_number":1,"race_name":"R1","distance_m":1200,"start_time":"\#(ISO8601DateFormatter().string(from: past))","placings":[],"deductions":[],"runners":[]}]"#
            return StubURLProtocol.respond(to: request, data: Data(race.utf8))
        }
        let client = PuntersEdgeClient(
            session: session,
            diskCache: ResultsDiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent("PE-\(UUID().uuidString)")),
            apiKey: { "TEST-KEY" }, recordCreditsRemaining: { _ in },
            usageMeter: usage.meter, now: { .now }
        )

        _ = try await client.meetings(on: past)
        _ = try await client.meetings(on: past)
        #expect(usage.value?.count == 2) // one results look-up costs 2 credits; the second is free
    }
}

/// In-memory daily usage, so tests never touch the app's saved count.
final class UsageBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: PuntersEdgeDailyUsage?
    private let limit: Int

    /// - Parameter limit: The daily limit the meter enforces.
    init(limit: Int = PuntersEdgeDailyLimit.defaultLimit) {
        self.limit = limit
    }

    /// The usage saved so far, if any.
    var value: PuntersEdgeDailyUsage? { lock.withLock { stored } }

    /// - Parameter usage: The usage to save.
    func store(_ usage: PuntersEdgeDailyUsage) { lock.withLock { stored = usage } }

    /// A meter that reads and writes this box.
    var meter: PuntersEdgeUsageMeter {
        let limit = limit
        return PuntersEdgeUsageMeter(limit: { limit }, load: { self.value }, save: { self.store($0) })
    }
}
