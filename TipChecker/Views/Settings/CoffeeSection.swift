// CoffeeSection.swift
// TipChecker · Views/Settings
//
// The "Support TipChecker" section in Settings: three optional coffees with
// Apple's prices. No pop-ups, nothing locked. The logic is in `CoffeeStore`.

import SwiftUI

/// "Shout me a coffee": shown only when Apple supplied the coffees.
struct CoffeeSection: View {
    @Environment(CoffeeStore.self) private var store

    var body: some View {
        if !store.coffees.isEmpty {
            Section {
                ForEach(store.coffees) { coffee in
                    Button {
                        Task { await store.buy(coffee) }
                    } label: {
                        HStack {
                            Label(coffee.name, systemImage: "cup.and.saucer")
                            Spacer()
                            if store.buying == coffee.id { ProgressView() } else { Text(coffee.price).monospacedDigit() }
                        }
                        .frame(minHeight: 44)
                    }
                    .disabled(store.buying != nil)
                    .accessibilityLabel("\(coffee.name), \(coffee.price)")
                }
                if let message = store.message {
                    Label(message, systemImage: store.details == nil ? "heart.fill" : "exclamationmark.triangle")
                        .foregroundStyle(store.details == nil ? Color.accentColor : .red)
                    if let details = store.details { ErrorDetailsDisclosure(details: details) }
                }
            } header: {
                Text("Support TipChecker")
            } footer: {
                Text("TipChecker is free. If it's useful to you, you can shout me a coffee. It's completely optional and unlocks nothing. Thank you!")
            }
        }
    }
}
