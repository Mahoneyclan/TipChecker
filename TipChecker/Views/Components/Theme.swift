// Theme.swift
// TipChecker · Views/Components
//
// The app's few shared colours and card style, from the approved redesign
// (docs/DECISIONS.md, 2026-11-08).

import SwiftUI
import UIKit

/// Shared colours. Green (the asset catalog's AccentColor) marks where you
/// are; orange always means "the friend's tip". Each has a lighter Dark Mode
/// shade so text on it keeps its contrast.
enum Theme {
    /// The friend's tip: buttons, stars and the tip card.
    static let tip = Color(light: 0xC2570C, dark: 0xF08A3E)
    /// Text on a pale tip background.
    static let tipText = Color(light: 0x9A4508, dark: 0xF5A465)
    /// The pale background of the tip summary card.
    static let tipBackground = Color(light: 0xFFF4EA, dark: 0x3A2414)
    /// "Placed" badge text and its pale background on History.
    static let placedText = Color(light: 0x1D4F8A, dark: 0x8DB8EC)
    static let placedBackground = Color(light: 0xE5EEF8, dark: 0x1B2A3D)
    /// Filled chips: a race already run, a price box.
    static let chipFill = Color(.tertiarySystemFill)
    /// Corner radius for cards.
    static let cardRadius: CGFloat = 16
}

extension Color {
    /// A colour with separate light and dark shades, from hex values.
    ///
    /// - Parameters:
    ///   - light: The shade in Light Mode, e.g. 0x1E6B4F.
    ///   - dark: The shade in Dark Mode.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

extension View {
    /// The white (Dark Mode: dark grey) rounded card the redesign uses.
    func card() -> some View {
        background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
    }
}
