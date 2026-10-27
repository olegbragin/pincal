//
//  VibeColorHex.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import SwiftUI

/// Renders a `Color` as the hex text a `PinVibeColor` stores.
///
/// The seeder needs this and nothing else does: a static `PCVibe` holds SwiftUI colours, while a
/// persisted vibe stores raw bytes and treats a hex string as text. Going through `Color.resolve`
/// rather than reading `UIColor`/`NSColor` directly is what keeps this one implementation on both
/// platforms — an asset-catalog colour is resolved against the environment it is given, and there
/// is no second code path for AppKit that could format it differently.
///
/// Light is deliberate, not incidental. Asset colours carry a dark variant, and seeding from
/// whichever scheme the seeding device happened to be in would make the initial vibe differ
/// between users for a reason nothing on screen explains. Light is the scheme the static themes
/// were drawn for, so it is the one the seed records.
enum VibeColorHex {
    /// The hex text for `color`, resolved as if the interface were in light mode.
    static func hexString(for color: Color) -> String {
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        let resolved = color.resolve(in: environment)
        return hexString(
            red: Double(resolved.red),
            green: Double(resolved.green),
            blue: Double(resolved.blue),
            alpha: Double(resolved.opacity)
        )
    }

    /// `#RRGGBB`, or `#RRGGBBAA` when the colour is not fully opaque.
    ///
    /// The alpha byte is omitted when it is `255` rather than always appended: `#RRGGBB` is what
    /// a person types into the editor's value field, and a stored value that read `#FF0000FF`
    /// would disagree with the opacity field beside it for no benefit. Components are rounded
    /// rather than truncated so a colour that came from a `0…1` float survives the round trip.
    static func hexString(red: Double, green: Double, blue: Double, alpha: Double) -> String {
        let red = byte(red)
        let green = byte(green)
        let blue = byte(blue)
        let alpha = byte(alpha)

        if alpha == 255 {
            return String(format: "#%02X%02X%02X", red, green, blue)
        }
        return String(format: "#%02X%02X%02X%02X", red, green, blue, alpha)
    }

    /// One colour component as an 8-bit value, clamped rather than wrapped.
    ///
    /// `Color.Resolved` can report outside `0…1` for extended-range colours, and a component that
    /// wrapped would turn an over-bright red into a dark one.
    private static func byte(_ component: Double) -> Int {
        let clamped = min(max(component, 0), 1)
        return Int((clamped * 255).rounded())
    }
}
