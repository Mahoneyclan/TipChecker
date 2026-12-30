// SettleResultView.swift
// TipChecker · Views/History
//
// Sheet for typing in or correcting a tip's result by hand.

import SwiftUI
import SwiftData

/// Lets the user type in the actual top-3 finishing runner numbers once
/// a race is run, plus the tip's own finishing position and the field
/// size for the place result, so the Scoreboard has something to
/// compare against.
/// The manual fallback and correction screen: most tips are settled
/// automatically by `TipRecordSettlementService` when History opens.
///
/// Nothing, notes included, is written to the record until Save; Cancel
/// discards every edit. The rules live in `SettleResultInput`.
struct SettleResultView: View {
    /// The tip being settled.
    let record: TipRecord
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var input = SettleResultInput()
    @State private var notes = ""
    @State private var saveError: Error?

    private var validationMessage: String? {
        input.validationMessage(tipNumber: record.friendTipRunnerNumber)
    }

    /// The result form with Cancel and Save.
    var body: some View {
        NavigationStack {
            Form {
                Section("Race") {
                    Text("\(record.track) · \(record.raceName)")
                    Text("Friend's tip: No. \(record.friendTipRunnerNumber) \(record.friendTipRunnerName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    placingField("1st", text: $input.placings[0])
                    placingField("2nd", text: $input.placings[1])
                    placingField("3rd", text: $input.placings[2])
                } header: {
                    Text("Actual result (runner numbers)")
                } footer: {
                    if record.fieldRunnerNamesByNumber.isEmpty {
                        Text("This record was logged before runner names were saved with it, so only numbers can be shown here.")
                    }
                }

                Section {
                    Toggle("Scratched (didn't run)", isOn: $input.scratched)
                    LabeledContent("Finishing position") {
                        TextField("e.g. 4", text: $input.position)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    .disabled(input.scratched)
                    LabeledContent("Field size at the jump") {
                        TextField("Runners", text: $input.fieldSize)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("Friend's tip")
                } footer: {
                    // A blank winner just keeps Save disabled; anything else
                    // that's wrong is explained.
                    if let validationMessage, !input.placings[0].isEmpty {
                        Text(validationMessage)
                            .foregroundStyle(.red)
                    } else if input.scratched {
                        Text("A scratched tip is void: left out of the Scoreboard, not counted as a loss.")
                    } else {
                        Text("Used for the place result. Leave blank if unknown.")
                    }
                }

                if !record.fieldRunnerNamesByNumber.isEmpty {
                    Section("Field") {
                        ForEach(record.fieldRunnerNamesByNumber.sorted(by: { $0.key < $1.key }), id: \.key) { number, name in
                            LabeledContent("No. \(number)", value: name)
                                .font(.caption)
                        }
                    }
                }

                Section("Notes") {
                    TextField("Optional", text: $notes)
                }
            }
            .navigationTitle("Settle Result")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(validationMessage != nil)
                }
            }
            .alert("Couldn't save the result", isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your entries are still here. Try Save again.\n\nDetails: \(saveError?.localizedDescription ?? "")")
            }
            .onAppear {
                input = SettleResultInput(record: record)
                notes = record.notes ?? ""
            }
            // Typing the tip's number into a placing slot fills in its
            // position, so the common case needs no extra entry.
            .onChange(of: input.placings) {
                if input.position.isEmpty, let slot = input.slot(ofTip: record.friendTipRunnerNumber) {
                    input.position = String(slot)
                }
            }
        }
    }

    /// Shows the resolved runner name next to the field as soon as a
    /// valid known number is typed, instead of leaving you to remember
    /// or cross-check "was No. 6 the one I meant?" against memory.
    private func placingField(_ label: String, text: Binding<String>) -> some View {
        HStack {
            TextField(label, text: text)
                .keyboardType(.numberPad)
            if let number = Int(text.wrappedValue), let name = record.fieldRunnerNamesByNumber[number] {
                Spacer()
                Text(name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Writes the result and closes, or keeps the sheet open with an alert
    /// if the save fails. Why roll back on failure: otherwise the record
    /// would show the unsaved result until the app restarted, then lose it.
    private func save() {
        record.applyManualResult(
            placings: input.parsedPlacings,
            position: Int(input.position),
            scratched: input.scratched,
            fieldSize: Int(input.fieldSize)
        )
        record.notes = notes.isEmpty ? nil : notes
        do {
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            saveError = error
        }
    }
}
