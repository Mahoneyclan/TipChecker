// APIKeyField.swift
// TipChecker · Views/Components
//
// The hidden PuntersEdge key field with Apple's Paste button beside it,
// used by setup and Settings › PuntersEdge key.

import SwiftUI

/// A hidden key field with a Paste button.
///
/// Why: pasting into a hidden field that already held text proved
/// unreliable on device; the Paste button puts the clipboard straight into
/// the field. It needs no clipboard permission prompt.
struct APIKeyField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack {
            SecureField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            PasteButton(payloadType: String.self) { strings in
                guard let pasted = strings.first else { return }
                Task { @MainActor in text = pasted }
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.capsule)
        }
    }
}
