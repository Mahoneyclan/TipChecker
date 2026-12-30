// SettleResultInputTests.swift
// TipCheckerTests
//
// Tests for the Settle Result rules and the shared ordinal formatter.

import Foundation
import Testing
@testable import TipChecker

/// Hand-entered result validation and position text.
struct SettleResultInputTests {
    /// One typed result and the message Settle Result should show (nil = can save).
    struct Case: Sendable, CustomTestStringConvertible {
        let placings: [String]
        var position = ""
        var fieldSize = ""
        var scratched = false
        var tip = 9
        let message: String?
        var testDescription: String { "\(placings) pos \(position) tip \(tip) → \(message ?? "ok")" }
    }

    @Test(arguments: [
        Case(placings: ["4", "7", "1"], position: "2", fieldSize: "10", tip: 7, message: nil),
        Case(placings: ["5", "", ""], message: nil),                                   // just the winner is enough
        Case(placings: ["4", "7", "1"], position: "3", message: nil),                  // dead heat for 3rd
        Case(placings: ["4", "4", ""], message: "The same runner can't fill two places."),
        Case(placings: ["0", "", ""], message: "Runner numbers start at 1."),
        Case(placings: ["", "3", ""], message: "Enter the winner's runner number."),
        Case(placings: ["5", "", "8"], message: "Enter 2nd place before 3rd."),        // refused, not dropped
        Case(placings: ["4", "7", "1"], position: "1",
             message: "The tip isn't in the places above, so its position must be 3 or more."),
        Case(placings: ["4", "", ""], position: "1",
             message: "The tip isn't in the places above, so its position must be 2 or more."),
        Case(placings: ["4", "7", ""], position: "3", tip: 7,
             message: "The tip is entered as 2nd above, so its position can't be 3."),
        Case(placings: ["4", "7", "1"], scratched: true, message: nil),
        Case(placings: ["4", "7", "1"], scratched: true, tip: 7, message: "A scratched tip can't be in the places above."),
        Case(placings: ["4", "7", "1"], position: "5", scratched: true,
             message: "A scratched tip has no finishing position. Clear it, or turn off Scratched."),
    ])
    func eachTypedResultGetsTheRightMessage(_ example: Case) {
        var input = SettleResultInput()
        input.placings = example.placings
        input.position = example.position
        input.fieldSize = example.fieldSize
        input.scratched = example.scratched
        #expect(input.validationMessage(tipNumber: example.tip) == example.message)
    }

    @Test func aWinnerOnlyResultSavesJustTheWinner() {
        var input = SettleResultInput()
        input.placings = ["5", "", ""]
        #expect(input.parsedPlacings == [5])
    }

    @Test(arguments: [(1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (11, "11th"), (12, "12th"), (13, "13th"),
                      (21, "21st"), (22, "22nd"), (23, "23rd"), (101, "101st"), (111, "111th")])
    func ordinalsUseTheRightSuffix(number: Int, expected: String) {
        #expect(Ordinal.string(number) == expected)
        #expect(Ordinal.string(orDash: nil) == "—")
    }
}
