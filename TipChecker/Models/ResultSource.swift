// ResultSource.swift
// TipChecker · Models
//
// Where a logged tip's result came from, and which source may replace it.

import Foundation

/// Where a `TipRecord`'s result came from.
///
/// - Important: Raw values are stored in `TipRecord.resultSourceRaw`;
///   never rename them.
enum ResultSource: String, CaseIterable {
    /// Typed in by the user in Settle Result.
    case manual
    /// PuntersEdge `/results` (auto-settlement, or logging a race already run).
    case puntersEdge

    /// Precedence: a result typed by the user is never replaced
    /// automatically, because they typed it to correct or fill in what
    /// the feeds had. Any automatic result may be replaced by a newer one.
    ///
    /// - Parameter current: The record's current source; nil when it has
    ///   no result or its source wasn't recorded (records before V4).
    /// - Returns: Whether an automatic result may overwrite it.
    static func automaticResultMayReplace(_ current: ResultSource?) -> Bool {
        current != .manual
    }
}
