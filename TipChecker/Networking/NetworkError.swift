// NetworkError.swift
// TipChecker · Networking
//
// Errors thrown by the provider clients, with the messages shown on screen.

import Foundation

/// Failures from PuntersEdge requests.
///
/// Security: `errorDescription` is the plain message shown on screen and
/// never contains server output; raw detail goes in `technicalDetails`,
/// shown only behind a "Details" disclosure and length-capped.
enum NetworkError: LocalizedError {
    /// The provider's credentials aren't set in Settings.
    case missingCredentials(provider: String)
    /// The response wasn't HTTP.
    case invalidResponse
    /// A non-2xx status, with the response body if it was readable.
    case httpStatus(Int, body: String?)
    /// The JSON didn't match the expected shape.
    case decoding(underlying: Error)
    /// The date is further ahead than race fields are published
    /// (`PuntersEdgeClient.maximumDaysAhead`); nothing was sent.
    case notPublishedYet
    /// Today's PuntersEdge requests reached the user's daily limit
    /// (`PuntersEdgeDailyLimit`); nothing was sent.
    case dailyLimitReached(limit: Int)

    /// Longest `technicalDetails` shown; a full HTML error page would
    /// otherwise flood the screen.
    static let maxDetailsLength = 500

    /// The plain-language message shown to the user: what happened and what
    /// to do. Never includes server output.
    var errorDescription: String? {
        switch self {
        case .missingCredentials(let provider):
            return "\(provider) sign-in details aren't complete. Add them in Settings."
        case .invalidResponse:
            return "The server returned an unexpected response. Try again later."
        case .httpStatus(let code, _):
            switch code {
            case 200..<300: return "The server reported an error. Try again later."
            case 401, 403: return "The server refused access (error \(code)). Check your credentials in Settings."
            case 429: return "Too many requests (error 429). Wait a minute and try again."
            case 500...: return "The server is having problems (error \(code)). Try again later."
            default: return "The request failed (error \(code)). Try again later."
            }
        case .decoding:
            return "The server's response wasn't in the expected format. Try again later."
        case .notPublishedYet:
            return "Race fields are published 2 to 3 days before race day, so this date has none yet. Pick an earlier date."
        case .dailyLimitReached(let limit):
            return "You've used today's limit of \(limit) PuntersEdge credits. Races you've already looked at still work. To keep going, raise the limit in Settings, or try again tomorrow."
        }
    }

    /// Technical detail for the "Details" disclosure: the response body or
    /// the failing JSON path, capped at `maxDetailsLength` characters.
    /// Nil when there's nothing beyond the plain message.
    var technicalDetails: String? {
        let raw: String
        switch self {
        case .httpStatus(let code, let body):
            guard let body, !body.isEmpty else { return nil }
            raw = "HTTP \(code): \(body)"
        case .decoding(let underlying):
            raw = Self.describe(decodingError: underlying)
        case .missingCredentials, .invalidResponse, .notPublishedYet, .dailyLimitReached:
            return nil
        }
        guard raw.count > Self.maxDetailsLength else { return raw }
        return String(raw.prefix(Self.maxDetailsLength)) + "…"
    }

    /// Details for any error: `technicalDetails` for a `NetworkError`, nil otherwise.
    ///
    /// - Parameter error: Any error thrown by a provider.
    /// - Returns: Text for the "Details" disclosure, or nil.
    static func details(for error: Error) -> String? {
        (error as? NetworkError)?.technicalDetails
    }

    /// `DecodingError`'s own `localizedDescription` is a generic,
    /// unhelpful string ("The data couldn't be read because it isn't in
    /// the correct format") with no indication of which field or JSON
    /// path actually failed. PuntersEdge has surprised us with schema
    /// quirks three separate times already (barrier typing, null
    /// `runners`, null `race_id`) — surfacing the real coding path and
    /// debug description in `technicalDetails` means the next one shows up
    /// under "Details" self-diagnosed instead of requiring a live curl
    /// session to find.
    private static func describe(decodingError error: Error) -> String {
        guard let decodingError = error as? DecodingError else {
            return error.localizedDescription
        }
        func path(_ context: DecodingError.Context) -> String {
            context.codingPath.map(\.stringValue).joined(separator: ".")
        }
        switch decodingError {
        case .keyNotFound(let key, let context):
            return "missing key '\(key.stringValue)' at \(path(context))"
        case .typeMismatch(let type, let context):
            return "type mismatch (expected \(type)) at \(path(context)): \(context.debugDescription)"
        case .valueNotFound(let type, let context):
            return "missing value (expected \(type)) at \(path(context))"
        case .dataCorrupted(let context):
            return "malformed data at \(path(context)): \(context.debugDescription)"
        @unknown default:
            return decodingError.localizedDescription
        }
    }
}
