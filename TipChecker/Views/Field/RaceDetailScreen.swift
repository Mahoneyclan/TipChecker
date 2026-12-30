// RaceDetailScreen.swift
// TipChecker · Views/Field
//
// Race Detail with a header for moving between races: a course menu and a
// button per race at that course, so you don't have to go back to Races.

import SwiftUI

/// Hosts `RaceDetailView` for whichever race is picked in the header.
struct RaceDetailScreen: View {
    /// The courses shown on the Races tab, to switch between.
    let meetings: [Meeting]
    @State private var race: Race

    /// - Parameters:
    ///   - race: The race opened.
    ///   - meetings: The courses on the Races tab that day (the race's own
    ///     included); empty shows the race alone.
    init(race: Race, meetings: [Meeting]) {
        _race = State(initialValue: race)
        self.meetings = meetings
    }

    private var meeting: Meeting? {
        meetings.first { $0.id == race.meetingId }
    }

    var body: some View {
        RaceDetailView(race: race)
            // A new race gets a fresh view and loads its own odds and form.
            .id(race.id)
            .safeAreaInset(edge: .top, spacing: 0) {
                if let meeting {
                    header(for: meeting)
                }
            }
    }

    /// The race to open when switching course: the first not yet run, else
    /// the first.
    static func openingRace(of meeting: Meeting) -> Race? {
        let now = Date.now
        return meeting.races.first { !$0.isSettled && $0.startTime > now } ?? meeting.races.first
    }

    private func header(for meeting: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Menu {
                ForEach(meetings) { other in
                    Button(other.track) { race = Self.openingRace(of: other) ?? race }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(meeting.track).font(.headline)
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold))
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .overlay(Capsule().strokeBorder(Color(.separator)))
            }
            .accessibilityLabel("Course: \(meeting.track). Change course")

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(meeting.races) { other in
                            let selected = other.id == race.id
                            Button("R\(other.raceNumber)") { race = other }
                                .font(.subheadline.weight(selected ? .bold : .semibold))
                                .frame(minWidth: 44, minHeight: 44)
                                .foregroundStyle(selected ? Color.white : Color.secondary)
                                .background(selected ? Color.accentColor : Theme.chipFill, in: Capsule())
                                .buttonStyle(.plain)
                                .accessibilityLabel("Race \(other.raceNumber)")
                                .accessibilityAddTraits(selected ? .isSelected : [])
                                .id(other.id)
                        }
                    }
                }
                .onAppear { proxy.scrollTo(race.id, anchor: .center) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}
