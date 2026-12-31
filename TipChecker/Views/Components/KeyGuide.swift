// KeyGuide.swift
// TipChecker · Views/Components
//
// "How do I get a key?": steps for getting a free PuntersEdge key, shown on
// the setup screen and in Settings › PuntersEdge key.

import SwiftUI

/// The steps, collapsed until tapped, with links to PuntersEdge's own pages.
/// Wording checked against PuntersEdge's public pages on 2026-12-31.
struct KeyGuide: View {
    private static let signUpURL = URL(string: "https://puntersedge.online/api/pricing")
    private static let consoleURL = URL(string: "https://puntersedge.online/api/console")

    private static let steps = [
        "Open PuntersEdge's sign-up page with the link below and choose Get free API key. You need to be 18 or over.",
        "Choose the Free plan, not the Plus trial, which needs a card. Enter your email, tick that you accept their terms, and tap Get free API key. You can skip the other questions.",
        "Open the email from PuntersEdge and tap the verification link. They'll then email you your key.",
        "Copy the key from that email.",
        "Come back to TipChecker and paste it in.",
    ]

    var body: some View {
        DisclosureGroup("How do I get a key?") {
            Text("You need your own free key. It takes about two minutes, and you don't need a card.")
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline) {
                    Text("\(index + 1).").monospacedDigit()
                    Text(step)
                }
                .accessibilityElement(children: .combine)
            }
            Text("Your key is just for you, so please don't share it. The free plan gives \(PuntersEdgeCredits.freePlanMonthly.formatted()) credits a month, starting again on the 1st.")
            Text("Lost your key? Sign in to your PuntersEdge account, choose Email me a key, then paste the new one here.")
            if let url = Self.consoleURL {
                Link("Open Your PuntersEdge Account", destination: url)
            }
        }
        if let url = Self.signUpURL {
            Link("Get a free key from PuntersEdge", destination: url)
        }
    }
}
