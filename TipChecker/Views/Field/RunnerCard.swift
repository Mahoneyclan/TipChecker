// RunnerCard.swift
// TipChecker · Views/Field
//
// One runner on Race Detail: name, connections, recent finishes, Win and
// Place prices, its Market and Form ranks, and the friend's-tip button.

import SwiftUI

/// A runner's card. The friend's tip has an orange border and a filled
/// orange button; a scratched runner is greyed out with no button.
struct RunnerCard: View {
    let runner: Runner
    let marketScore: MarketScore?
    let formScore: FormScore?
    let isFriendTip: Bool
    /// Called when the tip button is tapped.
    let onTipTapped: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                details
                Spacer(minLength: 0)
                if !runner.scratched { prices }
            }
            if runner.scratched {
                Text("Scratched")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            } else {
                pills
                tipButton
            }
        }
        .padding(14)
        .card()
        .overlay {
            if isFriendTip {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Theme.tip, lineWidth: 2)
            }
        }
        .opacity(runner.scratched ? 0.55 : 1)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            (Text("\(runner.number). \(runner.name)").font(.headline)
                + Text(runner.barrier.map { " (\($0))" } ?? "").font(.subheadline).foregroundStyle(.secondary))
                .strikethrough(runner.scratched)
            let connections = [runner.jockey.map { "J: \($0)" }, runner.trainer.map { "T: \($0)" }].compactMap { $0 }
            if !connections.isEmpty {
                Text(connections.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let lastStarts = RunnerBadges.lastStarts(runner.form) {
                Text("Last starts: \(lastStarts)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var prices: some View {
        HStack(spacing: 6) {
            PriceBox(label: "Win", price: runner.market?.winOdds, isFavourite: marketScore?.marketRank == 1)
            PriceBox(label: "Place", price: runner.market?.placeOdds, isFavourite: false)
        }
    }

    private var pills: some View {
        FlowLayout(spacing: 6) {
            if let position = runner.finishingPosition {
                Pill(text: "Finished \(Ordinal.string(position))", style: position == 1 ? .strong : .plain)
            }
            if let rank = marketScore?.marketRank {
                Pill(text: "Market \(Ordinal.string(rank))", style: rank == 1 ? .strong : .plain)
            }
            if let rank = formScore?.rank {
                Pill(text: "Form \(Ordinal.string(rank))", style: rank == 1 ? .strong : .plain)
            }
            ForEach(RunnerBadges.labels(runner.form), id: \.self) { label in
                Pill(text: label, style: .info)
            }
        }
    }

    private var tipButton: some View {
        Button(action: onTipTapped) {
            Label(isFriendTip ? "Friend's tip · tap to remove" : "Set as friend's tip", systemImage: isFriendTip ? "star.fill" : "star")
                .font(.subheadline.weight(isFriendTip ? .bold : .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isFriendTip ? Color.white : Color.primary)
                .background {
                    if isFriendTip {
                        RoundedRectangle(cornerRadius: 12).fill(Theme.tip)
                    } else {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(Color(.separator))
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFriendTip ? "\(runner.name) is the friend's tip. Remove" : "Set \(runner.name) as friend's tip")
    }
}

/// A Win or Place price; "FAV" under the market favourite's Win price.
private struct PriceBox: View {
    let label: String
    let price: Double?
    let isFavourite: Bool

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(price.map { String(format: "%.2f", $0) } ?? "—")
                .font(.headline.monospacedDigit())
            if isFavourite {
                Text("FAV")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .frame(minWidth: 58, minHeight: 52)
        .background(Theme.chipFill, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

/// A small rounded label: a rank or a form fact.
private struct Pill: View {
    enum Style { case plain, strong, info }
    let text: String
    let style: Style

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .foregroundStyle(style == .strong ? Color.accentColor : (style == .info ? Color.blue : Color.secondary))
            .background(
                (style == .strong ? Color.accentColor : (style == .info ? Color.blue : Color.secondary)).opacity(0.12),
                in: RoundedRectangle(cornerRadius: 8)
            )
    }
}
