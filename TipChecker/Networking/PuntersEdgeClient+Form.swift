// PuntersEdgeClient+Form.swift
// TipChecker · Networking
//
// Form: every runner's recent runs in one race, from one `/form` call.

import Foundation

extension PuntersEdgeClient {
    /// Form for every runner in the race, as it stood at the race's start
    /// (PuntersEdge never includes the race's own result).
    ///
    /// Costs 3 credits per race, once per launch (`formCache`). Why cache for
    /// the whole launch: a horse's past runs don't change before the race.
    /// The race is named by its PuntersEdge id when it has one, else by
    /// venue, meeting day and race number (a race on a card that no
    /// bookmaker lists yet has no id).
    ///
    /// - Parameter race: The race whose field to look up.
    /// - Returns: Form keyed by runner number (up to 10 past runs each);
    ///   runners with no runs are absent.
    /// - Throws: `NetworkError` on missing key, HTTP or decoding failures.
    func formRecords(for race: Race) async throws -> [Int: FormRecord] {
        if let cached = formCache[race.id] { return cached }
        var query = ["runs": "10"]
        if UUID(uuidString: race.id) != nil {
            query["race_id"] = race.id
        } else {
            query["venue"] = race.track
            query["meeting_date"] = Self.resultsDateFormatter.string(from: race.startTime)
            query["race_number"] = String(race.raceNumber)
        }
        let form: PEFieldForm = try await get(path: "/v1/racing/form", query: query)
        let records = PuntersEdgeMapper.formRecords(from: form)
        formCache[race.id] = records
        return records
    }
}
