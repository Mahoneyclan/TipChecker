// NetworkSession.swift
// TipChecker · Networking
//
// The one URLSession both API clients use, with timeouts and an honest
// User-Agent.

import Foundation

/// Shared network configuration for PuntersEdge requests.
enum NetworkSession {
    /// Seconds a request may wait for data before failing. The system default
    /// (60s) left a spinner up for a minute when a server stalled; the API
    /// normally answers in well under a second.
    static let requestTimeout: TimeInterval = 20

    /// Seconds a whole request, including retries of the connection, may take.
    static let resourceTimeout: TimeInterval = 60

    /// Identifies the app to the API providers, e.g. "TipChecker/1.0 (personal iOS app)".
    static var userAgent: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return "TipChecker/\(version) (personal iOS app)"
    }

    /// The session `PuntersEdgeClient` uses by default.
    /// Security: ephemeral configuration, so no cookies, credentials or
    /// responses are written to the on-disk URL cache.
    static let shared: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.timeoutIntervalForResource = resourceTimeout
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: configuration)
    }()
}
