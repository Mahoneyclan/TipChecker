// ScoreboardView.swift
// TipChecker · Views/History
//
// The green scoreboard card on History: the friend's tips settled, won and
// placed, what the odds expected, and how backing the favourites compares.

import SwiftUI

/// The friend's record from settled `TipRecord`s, laid out as the approved
/// redesign (docs/DECISIONS.md, 2026-11-08). Counting rules are in
/// `ScoreboardStats`.
struct ScoreboardView: View {
    /// All logged tips.
    let records: [TipRecord]

    private static let onGreen = Color.white.opacity(0.82)

    var body: some View {
        let stats = ScoreboardStats(records: records)
        VStack(alignment: .leading, spacing: 14) {
            Text("Your friend's tips")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Self.onGreen)

            HStack(alignment: .top, spacing: 8) {
                figure("\(stats.counted)", caption: "tips settled")
                figure("\(stats.tipWins)", caption: "won · \(Self.percent(stats.tipWins, of: stats.counted))")
                figure("\(stats.tipPlaces)", caption: "placed · \(Self.percent(stats.tipPlaces, of: stats.placeEligible))")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.accessibilityText(stats))

            if stats.oddsEligible > 0 {
                Text(Self.expectedLine(stats))
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }

            ForEach(Self.notes(stats), id: \.self) { note in
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Self.onGreen)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 20))
    }

    private func figure(_ value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title.weight(.bold))
            Text(caption)
                .font(.footnote)
                .foregroundStyle(Self.onGreen)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "The market expected 4.8 wins from these tips. Your friend got 6: 1.2
    /// more than expected." Names the tips it covers when some had no odds
    /// saved, since those aren't in it.
    static func expectedLine(_ stats: ScoreboardStats) -> String {
        let expected = String(format: "%.1f", stats.expectedWins)
        let which = stats.oddsEligible == stats.counted
            ? "these tips"
            : "the \(stats.oddsEligible) tip\(stats.oddsEligible == 1 ? "" : "s") with odds saved"
        let difference = Double(stats.oddsWins) - stats.expectedWins
        let verdict: String
        if abs(difference) < 0.05 {
            verdict = "about as expected."
        } else {
            verdict = "\(String(format: "%.1f", abs(difference))) \(difference > 0 ? "more" : "fewer") than expected."
        }
        return "The market expected \(expected) wins from \(which). Your friend got \(stats.oddsWins): \(verdict)"
    }

    /// The comparison with backing the favourites, then caveats.
    static func notes(_ stats: ScoreboardStats) -> [String] {
        var notes: [String] = []
        if stats.marketEligible > 0 || stats.formEligible > 0 {
            var parts: [String] = []
            if stats.marketEligible > 0 {
                parts.append("the market favourite won \(percent(stats.marketWins, of: stats.marketEligible)) (\(stats.marketWins) of \(stats.marketEligible))")
            }
            if stats.formEligible > 0 {
                parts.append("the form favourite \(percent(stats.formWins, of: stats.formEligible)) (\(stats.formWins) of \(stats.formEligible))")
            }
            notes.append("In the same races, \(parts.joined(separator: " and ")).")
        }
        if stats.scratched > 0 {
            notes.append("\(stats.scratched) scratched \(stats.scratched == 1 ? "tip" : "tips") not counted.")
        }
        if stats.tooFewToJudge {
            notes.append("Too few tips to judge yet (\(stats.counted) of \(ScoreboardStats.minimumToJudge)).")
        }
        return notes
    }

    /// "Friend: wins 30%, 3 of 10. Places 60%, 6 of 10."
    static func accessibilityText(_ stats: ScoreboardStats) -> String {
        "Friend: wins \(percent(stats.tipWins, of: stats.counted)), \(stats.tipWins) of \(stats.counted). "
            + "Places \(percent(stats.tipPlaces, of: stats.placeEligible)), \(stats.tipPlaces) of \(stats.placeEligible)."
    }

    /// "60%", or "—" with nothing to count.
    static func percent(_ part: Int, of total: Int) -> String {
        total > 0 ? String(format: "%.0f%%", Double(part) / Double(total) * 100) : "—"
    }
}
