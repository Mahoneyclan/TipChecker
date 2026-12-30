// HistoryComponents.swift
// TipChecker · Views/History
//
// The History tab's building blocks: the filter buttons, one tip's row and
// its Won/Placed/Lost badge.

import SwiftUI

/// "All", "Needs a result · 1", "Upcoming · 2".
struct HistoryFilterBar: View {
    @Binding var selection: HistoryFilter
    /// How many tips each filter shows.
    let counts: [HistoryFilter: Int]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HistoryFilter.allCases) { filter in
                    let selected = filter == selection
                    Button {
                        selection = filter
                    } label: {
                        Text(label(for: filter))
                            .font(.subheadline.weight(selected ? .semibold : .medium))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .foregroundStyle(selected ? Color(.systemBackground) : Color.primary)
                            .background(selected ? Color.primary : Color(.secondarySystemGroupedBackground), in: Capsule())
                            .overlay(Capsule().strokeBorder(selected ? Color.clear : Color(.separator)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func label(for filter: HistoryFilter) -> String {
        guard filter != .all, let count = counts[filter], count > 0 else { return filter.title }
        return "\(filter.title) · \(count)"
    }
}

/// One logged tip: the horse, where and at what price, and how it went.
struct HistoryRow: View {
    let record: TipRecord
    /// Opens Settle Result.
    let onEnterResult: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let outcome = TipOutcome(record, now: context.date)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(record.friendTipRunnerNumber). \(record.friendTipRunnerName)")
                        .font(.headline)
                    Text(HistoryList.detailLine(record, now: context.date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing(outcome, now: context.date)
            }
            .padding(14)
            .contentShape(Rectangle())
        }
    }

    @ViewBuilder
    private func trailing(_ outcome: TipOutcome, now: Date) -> some View {
        switch outcome {
        case .needsResult:
            Button("Enter result", action: onEnterResult)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.tipText)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.tip))
                .buttonStyle(.plain)
        case .upcoming:
            OutcomeBadge(text: "Starts \(StartTime.countdown(to: record.raceDate, now: now))",
                         systemImage: nil, foreground: .primary, background: Theme.chipFill)
        case .won:
            OutcomeBadge(text: "Won", systemImage: "checkmark.circle.fill", foreground: .white, background: .accentColor)
        case .placed:
            OutcomeBadge(text: "Placed", systemImage: "medal", foreground: Theme.placedText, background: Theme.placedBackground)
        case .lost:
            OutcomeBadge(text: "Lost", systemImage: "xmark.circle", foreground: .secondary, background: Theme.chipFill)
        case .scratched:
            OutcomeBadge(text: "Scratched", systemImage: "minus.circle", foreground: .secondary, background: Theme.chipFill)
        }
    }
}

/// A word with an icon, so the outcome never relies on colour alone.
private struct OutcomeBadge: View {
    let text: String
    let systemImage: String?
    let foreground: Color
    let background: Color

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .font(.footnote.weight(.bold))
        .foregroundStyle(foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(background, in: RoundedRectangle(cornerRadius: 8))
        .fixedSize()
    }
}
