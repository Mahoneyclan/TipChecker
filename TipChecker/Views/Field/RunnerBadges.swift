// RunnerBadges.swift
// TipChecker · Views/Field
//
// Short plain-English facts about a runner's form for Race Detail's cards:
// recent finishes ("2x912" style) and labels like "Won last start".

import Foundation

/// Reads a runner's past runs into the short facts the runner cards show.
enum RunnerBadges {
    /// Recent finishes, oldest first and the latest last, the way race
    /// cards print them: 1–9 as the digit, 10th or worse as "0", and "x" for
    /// a run with no placing (fell, pulled up).
    ///
    /// - Parameters:
    ///   - form: The runner's form.
    ///   - count: How many runs to show.
    /// - Returns: e.g. "2x912"; nil with no runs.
    static func lastStarts(_ form: FormRecord?, count: Int = 5) -> String? {
        guard let runs = form?.pastRuns, !runs.isEmpty else { return nil }
        return runs.prefix(count).reversed().map { run in
            guard let position = run.position else { return "x" }
            return position >= 10 ? "0" : String(position)
        }.joined()
    }

    /// Labels worth a glance, from the runner's form.
    ///
    /// - "Won last start": its latest run was a win.
    /// - "Places often": top three in at least half of 4 or more starts.
    ///
    /// - Parameter form: The runner's form.
    /// - Returns: The labels that apply, in that order.
    static func labels(_ form: FormRecord?) -> [String] {
        guard let form else { return [] }
        var labels: [String] = []
        if form.pastRuns.first?.position == 1 { labels.append("Won last start") }
        let stats = form.careerStats
        let placings = stats.wins + stats.seconds + stats.thirds
        if stats.starts >= 4, Double(placings) / Double(stats.starts) >= 0.5 { labels.append("Places often") }
        return labels
    }
}
