// NetworkErrorTests.swift
// TipCheckerTests
//
// Tests that on-screen error messages never contain server output, and
// that technical details are kept separately and length-capped.

import Foundation
import Testing
@testable import TipChecker

/// Plain messages versus technical details for `NetworkError`.
struct NetworkErrorTests {
    private let serverBody = #"{"detail":"hours_ahead must be <= 24","trace":"internal-xyz"}"#

    @Test(arguments: [200, 401, 403, 422, 429, 500, 503])
    func httpMessageNeverContainsTheBody(code: Int) throws {
        let error = NetworkError.httpStatus(code, body: serverBody)
        let message = try #require(error.errorDescription)
        #expect(!message.contains("hours_ahead"))
        #expect(!message.contains("internal-xyz"))
        #expect(error.technicalDetails == "HTTP \(code): \(serverBody)")
    }

    @Test func detailsAreCappedAtTheMaximumLength() throws {
        let error = NetworkError.httpStatus(500, body: String(repeating: "x", count: 5_000))
        let details = try #require(error.technicalDetails)
        #expect(details.count == NetworkError.maxDetailsLength + 1) // plus the "…"
        #expect(details.hasSuffix("…"))
    }

    @Test func decodingMessageIsPlainAndPathIsInDetails() throws {
        struct Payload: Decodable { let barrier: Int }
        let decodingError = try #require(throws: DecodingError.self) {
            try JSONDecoder().decode(Payload.self, from: Data(#"{"barrier":"11"}"#.utf8))
        }
        let error = NetworkError.decoding(underlying: decodingError)
        #expect(error.errorDescription?.contains("barrier") == false)
        #expect(error.technicalDetails?.contains("barrier") == true)
    }

    @Test func errorsWithoutServerOutputHaveNoDetails() {
        #expect(NetworkError.invalidResponse.technicalDetails == nil)
        #expect(NetworkError.notPublishedYet.technicalDetails == nil)
        #expect(NetworkError.missingCredentials(provider: "PuntersEdge").technicalDetails == nil)
        #expect(NetworkError.httpStatus(500, body: nil).technicalDetails == nil)
        #expect(NetworkError.details(for: CancellationError()) == nil)
    }

    @Test func missingCredentialsMessageCoversEveryField() {
        #expect(NetworkError.missingCredentials(provider: "PuntersEdge").errorDescription
                == "PuntersEdge sign-in details aren't complete. Add them in Settings.")
    }
}
