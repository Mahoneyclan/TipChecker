// StubURLProtocol.swift
// TipCheckerTests · Support
//
// Offline network stub: a URLSession whose requests are answered by a
// test-supplied handler, so API-client tests never touch the network.

import Foundation

/// Answers requests from a per-session handler. Each stubbed session gets a
/// unique token header, so tests running in parallel never see each other's
/// handlers.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    /// Returns the response for a request, or throws to simulate a network failure.
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    private static let tokenHeader = "X-Stub-Token"
    private static let registry = HandlerRegistry()

    /// Makes a session whose every request goes to `handler`.
    ///
    /// - Parameter handler: Produces the response for each request.
    /// - Returns: An ephemeral session wired to this stub.
    static func makeSession(handler: @escaping Handler) -> URLSession {
        let token = UUID().uuidString
        registry.set(handler, for: token)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = [tokenHeader: token]
        return URLSession(configuration: configuration)
    }

    /// A 200-or-other response with the given body and headers.
    ///
    /// - Parameters:
    ///   - request: The request being answered.
    ///   - status: HTTP status code.
    ///   - data: Response body.
    ///   - headers: Extra response headers.
    /// - Returns: The response pair a `Handler` returns.
    static func respond(to request: URLRequest, status: Int = 200, data: Data, headers: [String: String] = [:]) -> (HTTPURLResponse, Data) {
        // Force-unwraps are safe: the URL comes from a real request and the
        // initialiser only fails for an invalid HTTP version string.
        (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!, data)
    }

    /// The request body; `URLProtocol` receives POST bodies as a stream.
    ///
    /// - Parameter request: A request seen by a handler.
    /// - Returns: The body bytes, or empty data if there are none.
    static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let token = request.value(forHTTPHeaderField: Self.tokenHeader),
              let handler = Self.registry.handler(for: token) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

/// Lock-protected handler storage shared across test threads.
private final class HandlerRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var handlers: [String: StubURLProtocol.Handler] = [:]

    func set(_ handler: @escaping StubURLProtocol.Handler, for token: String) {
        lock.lock(); defer { lock.unlock() }
        handlers[token] = handler
    }

    func handler(for token: String) -> StubURLProtocol.Handler? {
        lock.lock(); defer { lock.unlock() }
        return handlers[token]
    }
}

/// Loads JSON fixtures bundled with the test target.
enum Fixture {
    private final class BundleToken {}

    /// - Parameter name: File name without extension, in `TipCheckerTests/Fixtures`.
    /// - Returns: The file's bytes.
    /// - Throws: `CocoaError(.fileNoSuchFile)` if the fixture isn't bundled,
    ///   so a missing fixture fails the test instead of passing silently.
    static func data(_ name: String) throws -> Data {
        guard let url = Bundle(for: BundleToken.self).url(forResource: name, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Data(contentsOf: url)
    }
}

/// Thread-safe log of the requests a stub received, so a test can check what
/// was sent (path, query, headers).
final class RequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [URLRequest] = []

    /// Every request received so far, in order.
    var requests: [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return stored
    }

    /// - Parameter request: A request the stub received.
    func append(_ request: URLRequest) {
        lock.lock(); defer { lock.unlock() }
        stored.append(request)
    }
}
