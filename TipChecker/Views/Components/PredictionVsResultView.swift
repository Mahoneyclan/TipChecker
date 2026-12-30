// PredictionVsResultView.swift
// TipChecker · Views/Components
//
// Settled-race summary on Race Detail: the winner, the market and form
// favourites, and the friend's tip, each with where it finished.

import SwiftUI

/// The direct "did the predictor identify a better alternative" answer
/// for a settled race — what the market and form ranked #1, what the
/// friend actually tipped, and how each fared against the real winner.
struct PredictionVsResultView: View {
    /// The outcomes to show; rows with no data are hidden.
    let summary: RaceDetailViewModel.PredictionVsResultSummary

    /// The summary rows.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let winner = summary.winner {
                row(label: "Winner", outcome: winner, tint: .green)
            }
            if let marketFavourite = summary.marketFavourite {
                row(label: "Market favourite", outcome: marketFavourite, tint: .green)
            }
            if let formFavourite = summary.formFavourite {
                row(label: "Form favourite", outcome: formFavourite, tint: .purple)
            }
            if let friendTip = summary.friendTip {
                row(label: "Friend's tip", outcome: friendTip, tint: Theme.tip)
            }
        }
        .padding(.vertical, 4)
    }

    private func row(label: String, outcome: RaceDetailViewModel.RunnerOutcome, tint: Color) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text("No. \(outcome.number) \(outcome.name)")
                .font(.caption.bold())
            Text(Ordinal.string(orDash: outcome.finishingPosition))
                .font(.caption.bold())
                .foregroundStyle(outcome.finishingPosition == 1 ? .green : tint)
        }
    }
}
