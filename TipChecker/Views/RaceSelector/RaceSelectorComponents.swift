// RaceSelectorComponents.swift
// TipChecker · Views/RaceSelector
//
// The building blocks of the Races tab: the day buttons, the "Next to
// start" cards, a course card with its race buttons, and the tracks summary.

import SwiftUI

/// Yesterday, today and the next two days as buttons, plus a calendar button
/// for any other day in range.
struct DayChipBar: View {
    @Binding var selectedDate: Date
    /// The days the calendar allows.
    let range: ClosedRange<Date>
    @State private var showingCalendar = false

    private static let label = AUCalendar.dayFormatter("EEE d")
    private static let fullLabel = AUCalendar.dayFormatter("EEE d MMMM")

    private var days: [Date] {
        let today = AUCalendar.sydneyNoon(for: .now)
        return (-1...2).compactMap { AUCalendar.calendar.date(byAdding: .day, value: $0, to: today) }
    }

    private var isOtherDay: Bool {
        !days.contains { AUCalendar.isSameDay($0, selectedDate) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ForEach(days, id: \.self) { day in
                    let selected = AUCalendar.isSameDay(day, selectedDate)
                    Button {
                        selectedDate = day
                    } label: {
                        Text(AUCalendar.isSameDay(day, .now) ? "Today" : Self.label.string(from: day))
                            .font(.subheadline.weight(selected ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(selected ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Button {
                    showingCalendar = true
                } label: {
                    Image(systemName: "calendar")
                        .frame(width: 44, height: 44)
                        .foregroundStyle(isOtherDay ? Color.white : Color.primary)
                        .background(isOtherDay ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isOtherDay ? "Pick a date, \(Self.label.string(from: selectedDate)) selected" : "Pick a date")
            }
            // A day from the calendar has no button of its own to show it's chosen.
            if isOtherDay {
                Text(Self.fullLabel.string(from: selectedDate))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .sheet(isPresented: $showingCalendar) {
            NavigationStack {
                DatePicker("Date", selection: $selectedDate, in: range, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    // Racing days are Sydney days. In the phone's own time zone the
                    // last day was greyed out anywhere behind Sydney (e.g. Brisbane).
                    .environment(\.timeZone, AUCalendar.timeZone)
                    .padding()
                    .navigationTitle("Pick a date")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingCalendar = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// A small heading over a group of cards, e.g. "NEXT TO START".
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .tracking(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One upcoming race: when it starts, what it is, and whether it's tipped.
struct NextToStartCard: View {
    let race: Race
    /// The friend's tip on this race, if logged.
    let tipName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text("\(StartTime.countdown(to: race.startTime, now: context.date)) · \(race.startTime.formatted(date: .omitted, time: .shortened))")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            Text("\(race.track) R\(race.raceNumber)")
                .font(.headline)
            Text(RaceSummary.line(for: race))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let tipName {
                Label("Tipped: \(tipName)", systemImage: "star.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.tipText)
            } else {
                Text("No tip yet")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// A course with a button for each of its races.
struct MeetingCard: View {
    let meeting: Meeting
    /// The friend's tip name for a race, if one is logged.
    let tipName: (Race) -> String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(meeting.track)
                    .font(.title3.weight(.bold))
                Spacer()
                Text("\(meeting.races.count) race\(meeting.races.count == 1 ? "" : "s")")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 8)], spacing: 8) {
                ForEach(meeting.races) { race in
                    NavigationLink(value: race) {
                        RaceChip(race: race, isTipped: tipName(race) != nil)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .card()
    }
}

/// One race's button: its number, then the winner once run or the start
/// time before. Green with a star when the friend has tipped it.
struct RaceChip: View {
    let race: Race
    let isTipped: Bool

    private var winner: Runner? {
        race.runners.first { $0.finishingPosition == 1 }
    }

    private var detail: String {
        if let winner { return "Won: \(winner.number)" }
        return race.startTime.formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        VStack(spacing: 1) {
            Text(isTipped ? "R\(race.raceNumber) ★" : "R\(race.raceNumber)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isTipped ? Color.white : Color.primary)
            Text(detail)
                .font(.caption)
                .foregroundStyle(isTipped ? Color.white : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.vertical, 2)
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(isTipped ? Color.accentColor : (winner != nil ? Theme.chipFill : Color.clear))
            if !isTipped && winner == nil {
                RoundedRectangle(cornerRadius: 10).strokeBorder(Color(.separator))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = ["Race \(race.raceNumber)"]
        if let winner {
            parts.append("won by number \(winner.number), \(winner.name)")
        } else {
            parts.append("starts \(race.startTime.formatted(date: .omitted, time: .shortened))")
        }
        if isTipped { parts.append("tipped") }
        return parts.joined(separator: ", ")
    }
}

/// Which chosen tracks aren't racing and which other courses are, with a
/// button to show every course.
struct TracksSummaryCard: View {
    /// Whether the day shown is today, for the wording.
    let isToday: Bool
    let notRacing: [String]
    let alsoRacing: [String]
    let showAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !notRacing.isEmpty {
                (Text(isToday ? "Not racing today: " : "Not racing that day: ").bold() + Text(notRacing.joined(separator: ", ")))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if !alsoRacing.isEmpty {
                (Text("Also racing: ").bold() + Text(alsoRacing.joined(separator: ", ")))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Show these too", action: showAll)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
    }
}

/// Short text about a race, shared by the Races cards.
enum RaceSummary {
    /// "1200m · BM64 · 10 runners", leaving out what isn't known.
    ///
    /// - Parameter race: The race.
    /// - Returns: The summary line.
    static func line(for race: Race) -> String {
        var parts: [String] = []
        if race.distanceMetres > 0 { parts.append("\(race.distanceMetres)m") }
        if race.grade != .ungraded { parts.append(race.grade.rawValue) }
        if race.isSettled || !race.runners.allSatisfy(\.scratched) {
            parts.append("\(race.fieldSize) runners")
        }
        return parts.isEmpty ? race.name : parts.joined(separator: " · ")
    }
}

/// "in 12 min" style countdowns.
enum StartTime {
    /// How long until a race starts, in plain words.
    ///
    /// - Parameters:
    ///   - start: The start time.
    ///   - now: The current time.
    /// - Returns: "in 12 min", "in 1 hr 5 min", or "starting now".
    static func countdown(to start: Date, now: Date) -> String {
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return "starting now" }
        if minutes < 60 { return "in \(minutes) min" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "in \(hours) hr" : "in \(hours) hr \(rest) min"
    }
}
