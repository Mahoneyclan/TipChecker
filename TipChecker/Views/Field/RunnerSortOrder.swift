// RunnerSortOrder.swift
// TipChecker · Views/Field
//
// How Race Detail orders its runners: by number, market rank, form rank
// or, for a race already run, finishing position.

import Foundation

/// A sort order for Race Detail's runner list.
///
/// - Important: Raw values are saved as the user's last choice
///   (`AppPreferences.runnerSortOrder`); never rename them.
enum RunnerSortOrder: String, CaseIterable, Identifiable {
    /// Saddlecloth number.
    case number
    /// Market rank, favourite first.
    case market
    /// Form rank, best form first.
    case form
    /// Finishing position; only for a race already run.
    case result

    /// `Identifiable` conformance: the raw value.
    var id: String { rawValue }

    /// The control's label.
    var label: String {
        switch self {
        case .number: "Number"
        case .market: "Market"
        case .form: "Form"
        case .result: "Result"
        }
    }

    /// The orders offered for a race: Result only once it has been run.
    ///
    /// - Parameter raceIsSettled: Whether the race has been run.
    /// - Returns: The orders, in display order.
    static func options(raceIsSettled: Bool) -> [RunnerSortOrder] {
        raceIsSettled ? [.result, .number, .market, .form] : [.number, .market, .form]
    }

    /// The order a race opens with: finishing order for a race already run,
    /// otherwise the user's last choice.
    ///
    /// - Parameters:
    ///   - raceIsSettled: Whether the race has been run.
    ///   - lastChoice: The saved last choice.
    /// - Returns: The order to start with.
    static func initial(raceIsSettled: Bool, lastChoice: RunnerSortOrder) -> RunnerSortOrder {
        if raceIsSettled { return .result }
        return lastChoice == .result ? .number : lastChoice
    }

    /// Sorts the runners. Scratched runners always go last; runners without
    /// the chosen rank (unpriced, no form, unplaced) go after the ranked
    /// ones. Ties and unranked runners are in number order.
    ///
    /// - Parameters:
    ///   - runners: The field.
    ///   - marketRank: A runner's market rank, if priced.
    ///   - formRank: A runner's form rank, if it has form.
    /// - Returns: The runners in this order.
    func sorted(_ runners: [Runner], marketRank: (Runner) -> Int?, formRank: (Runner) -> Int?) -> [Runner] {
        func rank(_ runner: Runner) -> Int? {
            switch self {
            case .number: nil
            case .market: marketRank(runner)
            case .form: formRank(runner)
            case .result: runner.finishingPosition
            }
        }
        return runners.sorted { lhs, rhs in
            let left = (lhs.scratched ? 1 : 0, rank(lhs) ?? .max, lhs.number)
            let right = (rhs.scratched ? 1 : 0, rank(rhs) ?? .max, rhs.number)
            return left < right
        }
    }
}
