//
//  VibeColorHexTests.swift
//  VibeEditorFeatureTests
//
//  Created by Oleg Bragin on 27.10.2026.
//

import SwiftUI
import Testing
@testable import VibeEditorFeature

/// The colour-to-text conversion the seeder stores.
///
/// Split into two groups on purpose: the formatting of known components is arithmetic and can be
/// pinned exactly, while `Color` resolution is the platform's job and is asserted on values whose
/// components are unambiguous (primaries, black) rather than on a mid-tone whose rounding could
/// legitimately differ by one.
@Suite("Vibe Color Hex Tests")
struct VibeColorHexTests {
    // MARK: - Formatting

    @Test("Opaque colors omit the alpha byte")
    func opaqueOmitsAlpha() {
        #expect(VibeColorHex.hexString(red: 1, green: 0, blue: 0, alpha: 1) == "#FF0000")
        #expect(VibeColorHex.hexString(red: 0, green: 1, blue: 0, alpha: 1) == "#00FF00")
        #expect(VibeColorHex.hexString(red: 0, green: 0, blue: 1, alpha: 1) == "#0000FF")
    }

    @Test("A translucent color includes its alpha byte")
    func translucentIncludesAlpha() {
        #expect(VibeColorHex.hexString(red: 1, green: 1, blue: 1, alpha: 0.5) == "#FFFFFF80")
        #expect(VibeColorHex.hexString(red: 0, green: 0, blue: 0, alpha: 0) == "#00000000")
    }

    @Test("Components round rather than truncate")
    func componentsRound() {
        // 0.5 × 255 is 127.5; truncating would store 7F and lose the colour the user picked.
        #expect(VibeColorHex.hexString(red: 0.5, green: 0.5, blue: 0.5, alpha: 1) == "#808080")
        #expect(VibeColorHex.hexString(red: 1 / 3, green: 2 / 3, blue: 0.25, alpha: 1) == "#55AA40")
    }

    /// `Color.Resolved` can report extended-range components, and a wrapped byte would turn an
    /// over-bright channel into a dark one rather than clamping it to full.
    @Test("Out-of-range components clamp instead of wrapping")
    func componentsClamp() {
        #expect(VibeColorHex.hexString(red: 2, green: -1, blue: 0, alpha: 1) == "#FF0000")
        #expect(VibeColorHex.hexString(red: 1, green: 1, blue: 1, alpha: 2) == "#FFFFFF")
    }

    // MARK: - Color resolution

    @Test("A SwiftUI color resolves to its components")
    func resolvesSwiftUIColor() {
        #expect(VibeColorHex.hexString(for: Color(red: 1, green: 0, blue: 0)) == "#FF0000")
        #expect(VibeColorHex.hexString(for: Color(red: 0, green: 0, blue: 0)) == "#000000")
        #expect(VibeColorHex.hexString(for: Color(red: 1, green: 1, blue: 1)) == "#FFFFFF")
    }

    @Test("A SwiftUI color's opacity is carried into the alpha byte")
    func resolvesOpacity() {
        #expect(VibeColorHex.hexString(for: Color(red: 0, green: 0, blue: 1, opacity: 0.5)) == "#0000FF80")
    }
}
