// ErrorDetailsDisclosure.swift
// TipChecker · Views/Components
//
// Collapsed "Details" row that reveals an error's technical text.

import SwiftUI

/// A collapsed "Details" disclosure under an error message. The text is
/// selectable so it can be copied when reporting a feed problem.
struct ErrorDetailsDisclosure: View {
    /// Technical detail, e.g. `NetworkError.technicalDetails`.
    let details: String

    /// The disclosure group, collapsed by default.
    var body: some View {
        DisclosureGroup("Details") {
            Text(details)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .font(.footnote)
    }
}
