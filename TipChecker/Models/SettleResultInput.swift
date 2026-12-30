// SettleResultInput.swift
// TipChecker · Models
//
// The rules for a hand-entered result on Settle Result: parsing the typed
// fields and deciding whether they can be saved.

import Foundation

/// The text typed into Settle Result, with the rules for validating and
/// reading it. A value type so the rules can be tested without the screen.
struct SettleResultInput: Equatable {
    /// Runner numbers typed for 1st, 2nd and 3rd (any may be blank).
    var placings: [String] = ["", "", ""]
    /// The tip's finishing position (blank = unknown).
    var position = ""
    /// Runners at the jump (blank = unknown).
    var fieldSize = ""
    /// Whether the tip was scratched (void, not a loss).
    var scratched = false

    /// Pre-fills the fields from a saved record.
    ///
    /// - Parameter record: The tip being settled.
    init(record: TipRecord) {
        for (index, number) in record.actualPlacings.prefix(3).enumerated() {
            placings[index] = String(number)
        }
        position = record.finishingPosition.map(String.init) ?? ""
        fieldSize = record.fieldSizeAtJump.map(String.init) ?? ""
        scratched = record.tipScratched
    }

    /// An empty form, for tests and previews.
    init() {}

    /// `actualPlacings` is positional (index 0 = winner, index 2 = 3rd).
    /// Validation refuses a gap (see `validationMessage(tipNumber:)`), so
    /// reading up to the first blank returns everything that was typed.
    /// Logging just the winner is fine.
    var parsedPlacings: [Int] {
        var result: [Int] = []
        for field in placings {
            guard let value = Int(field) else { break }
            result.append(value)
        }
        return result
    }

    /// 1-based placing slot the tip was typed into, if any.
    ///
    /// - Parameter tipNumber: The friend's tipped runner number.
    /// - Returns: 1, 2 or 3, or nil if the tip isn't among the placings.
    func slot(ofTip tipNumber: Int) -> Int? {
        placings.firstIndex { Int($0) == tipNumber }.map { $0 + 1 }
    }

    /// Why the form can't be saved, or nil when it can.
    ///
    /// Blank position and field size are fine (stored as unknown); anything
    /// typed must be a sensible number and agree with the placings.
    ///
    /// - Parameter tipNumber: The friend's tipped runner number.
    /// - Returns: A plain-language problem, or nil if the input is valid.
    func validationMessage(tipNumber: Int) -> String? {
        guard Int(placings[0]) != nil else { return "Enter the winner's runner number." }
        for (index, field) in placings.enumerated() where !field.isEmpty {
            guard let number = Int(field) else { return "The \(Ordinal.string(index + 1)) place must be a runner number." }
            if number < 1 { return "Runner numbers start at 1." }
        }
        // A gap would be silently dropped (`parsedPlacings` stops at it),
        // so ask for the missing place instead of losing what was typed.
        if let gap = placings.firstIndex(where: \.isEmpty),
           let later = placings[gap...].firstIndex(where: { !$0.isEmpty }) {
            return "Enter \(Ordinal.string(gap + 1)) place before \(Ordinal.string(later + 1))."
        }
        let numbers = placings.compactMap { Int($0) }
        if Set(numbers).count != numbers.count { return "The same runner can't fill two places." }

        if scratched {
            if slot(ofTip: tipNumber) != nil { return "A scratched tip can't be in the places above." }
            if !position.isEmpty { return "A scratched tip has no finishing position. Clear it, or turn off Scratched." }
        }

        let positionValue = Int(position)
        let fieldSizeValue = Int(fieldSize)
        if !position.isEmpty, positionValue == nil { return "Finishing position must be a number." }
        if !fieldSize.isEmpty, fieldSizeValue == nil { return "Field size must be a number." }
        if let positionValue, positionValue < 1 { return "Finishing position must be 1 or more." }
        if let fieldSizeValue, fieldSizeValue < 1 { return "Field size must be 1 or more." }
        if let positionValue, let fieldSizeValue, positionValue > fieldSizeValue {
            return "Finishing position can't be more than the field size."
        }
        // A dead heat can share a better position than the slot it was
        // typed into (e.g. listed 2nd, dead-heated for 1st), never worse.
        if let positionValue, let tipSlot = slot(ofTip: tipNumber), positionValue > tipSlot {
            return "The tip is entered as \(Ordinal.string(tipSlot)) above, so its position can't be \(positionValue)."
        }
        // A tip not listed above finished behind the listed runners, or
        // dead-heated with the last of them. A dead heat for a listed place
        // should be typed into the next slot instead.
        if let positionValue, slot(ofTip: tipNumber) == nil {
            let lowest = max(numbers.count, 2)
            if positionValue < lowest {
                return "The tip isn't in the places above, so its position must be \(lowest) or more."
            }
        }
        return nil
    }
}
