// PuntersEdgeCardMapper.swift
// TipChecker · Networking
//
// Turns PuntersEdge's acceptance card and field form into the app's Race,
// Runner and FormRecord types.

import Foundation

extension PuntersEdgeMapper {
    /// Every race on an acceptance card, with its full field.
    ///
    /// Emergencies are left out: they run only if another horse is
    /// scratched, and the card can't say which.
    ///
    /// - Parameter card: One day's decoded card.
    /// - Returns: The races; a race without a usable start time is skipped.
    static func cardRaces(from card: PEAcceptances) -> [Race] {
        card.meetings.elements.flatMap { meeting in
            meeting.races.elements.compactMap { race(from: $0, at: meeting.venue, on: card.date) }
        }
    }

    private static func race(from race: PEAcceptanceRace, at venue: String, on day: String) -> Race? {
        guard let startTime = startTime(onDay: day, localClock: race.startTimeLocal) else { return nil }
        let venueKey = VenueName.words(venue).joined(separator: "-")
        // Until a bookmaker lists the race there is no PuntersEdge id;
        // venue + race number + day is unique, as for settled races.
        let raceId = race.raceId ?? "\(venueKey)-r\(race.raceNumber)-\(day)"
        let text = race.conditions ?? race.raceClass ?? race.raceName ?? ""
        let runners = race.runners.elements
            .filter { $0.emergency != true }
            .map { runner in
                Runner(
                    id: "\(raceId)-\(runner.number)",
                    raceId: raceId,
                    number: runner.number,
                    name: runner.runnerName,
                    barrier: runner.barrier,
                    jockey: runner.jockey,
                    trainer: runner.trainer,
                    scratched: runner.scratched == true,
                    market: nil,
                    form: nil
                )
            }
        return Race(
            id: raceId,
            meetingId: meetingKey(venueId: venueKey, startTime: startTime),
            track: venue,
            raceNumber: race.raceNumber,
            name: race.raceName ?? "R\(race.raceNumber)",
            raceType: inferRaceType(from: text),
            grade: inferGrade(from: text, raceClass: race.raceClass),
            distanceMetres: race.distanceM ?? 0,
            startTime: startTime,
            runners: runners,
            country: RacingCountry.australia.rawValue
        )
    }

    /// The card's venue-local clock time ("2:45PM"), read as Sydney time.
    ///
    /// Why that's safe: the card names no time zone, and every Australian
    /// zone is the same as Sydney's or behind it. Reading a Perth or Adelaide
    /// time as Sydney time can only make the race look earlier than it
    /// is, never later, so "before the start" is never wrong in the
    /// hindsight direction. On race day `/events` gives the exact time.
    ///
    /// - Parameters:
    ///   - day: The card's Sydney day, `yyyy-MM-dd`.
    ///   - localClock: The local start time, e.g. "2:45PM"; nil if unknown.
    /// - Returns: The start time, or nil when either part can't be read.
    static func startTime(onDay day: String, localClock: String?) -> Date? {
        guard let localClock else { return nil }
        return cardTimeFormatter.date(from: "\(day) \(localClock.uppercased().replacingOccurrences(of: " ", with: ""))")
    }

    private static let cardTimeFormatter = AUCalendar.dayFormatter("yyyy-MM-dd h:mma")

    /// Form for each runner in a field-form answer, keyed by runner number.
    ///
    /// Only runs the horse actually ran count (scratchings are dropped),
    /// newest first, at most 10. The summary counts cover every run
    /// PuntersEdge holds, not just those 10.
    ///
    /// - Parameter form: One decoded field-form answer.
    /// - Returns: Form for runners with at least one run; others are absent.
    static func formRecords(from form: PEFieldForm) -> [Int: FormRecord] {
        var records: [Int: FormRecord] = [:]
        for runner in form.runners.elements {
            let runs = (runner.runs ?? [])
                .filter { $0.status == "ran" }
                .compactMap(pastRun(from:))
                .sorted { $0.date > $1.date }
            guard !runs.isEmpty else { continue }
            let stats = runner.stats
            let starts = stats?.starts ?? runs.count
            let wins = stats?.wins ?? runs.filter { $0.position == 1 }.count
            let places = stats?.places ?? runs.filter { ($0.position ?? 99) <= 3 }.count
            // The feed counts top-three finishes, not 2nds and 3rds apart;
            // `CareerStats` only ever adds them back up, so the split is moot.
            let career = CareerStats(starts: starts, wins: wins, seconds: max(places - wins, 0), thirds: 0)
            records[runner.number] = FormRecord(careerStats: career, pastRuns: Array(runs.prefix(10)))
        }
        return records
    }

    private static func pastRun(from run: PEFormRun) -> PastRun? {
        guard let date = run.startTime else { return nil }
        return PastRun(
            date: date,
            raceName: run.raceName ?? "",
            raceClass: run.raceClass,
            distanceMetres: run.distanceM ?? 0,
            trackCondition: run.trackCondition,
            position: run.position,
            starters: run.fieldSize ?? 0,
            margin: margin(run.margin),
            weight: run.weightKg,
            barrier: run.box,
            jockey: run.jockey,
            startingPrice: run.sp,
            trackName: run.venue ?? ""
        )
    }

    /// "1.8L" → 1.8 lengths; nil when it isn't a number of lengths.
    private static func margin(_ text: String?) -> Double? {
        guard let text else { return nil }
        return Double(text.replacingOccurrences(of: "L", with: ""))
    }
}
