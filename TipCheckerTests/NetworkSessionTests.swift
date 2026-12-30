// NetworkSessionTests.swift
// TipCheckerTests
//
// Tests for the shared network configuration: timeouts, User-Agent, and
// no on-disk caching.

import Foundation
import Testing
@testable import TipChecker

/// Checks `NetworkSession.shared` is configured as documented.
struct NetworkSessionTests {
    @Test func sessionHasShortTimeoutsAnHonestUserAgentAndNoDiskCache() {
        let configuration = NetworkSession.shared.configuration
        #expect(configuration.timeoutIntervalForRequest == 20)
        #expect(configuration.timeoutIntervalForResource == 60)
        #expect((configuration.httpAdditionalHeaders?["User-Agent"] as? String)?.hasPrefix("TipChecker/") == true)
        #expect((configuration.urlCache?.diskCapacity ?? 0) == 0)
    }
}
