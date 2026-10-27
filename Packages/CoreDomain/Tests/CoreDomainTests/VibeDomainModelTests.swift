//
//  VibeDomainModelTests.swift
//  CoreDomainTests
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import Testing
import CoreDomain

@Suite("Vibe Domain Model Tests")
struct VibeDomainModelTests {
    // MARK: - Fixtures

    private func hexColor(
        id: Int64 = 0,
        name: String = "Accent",
        role: VibeColorRole = .accent,
        hex: String = "#FF00AA"
    ) -> PinVibeColor {
        PinVibeColor(
            id: id,
            name: name,
            role: role.rawValue,
            type: VibeColorType.hex.rawValue,
            value: Data(hex.utf8)
        )
    }

    // MARK: - PinVibe

    @Test("A new vibe is unsaved, not a favorite, and has no colors")
    func newVibeDefaults() {
        let vibe = PinVibe(name: "Mine")

        #expect(vibe.id == 0)
        #expect(vibe.name == "Mine")
        #expect(vibe.isFavorite == false)
        #expect(vibe.colors.isEmpty)
    }

    @Test("Vibes that differ only by favorite are not equal and hash apart")
    func favoriteParticipatesInIdentity() {
        let plain = PinVibe(id: 1, name: "Same")
        var favorited = plain
        favorited.isFavorite = true

        #expect(plain != favorited)
        #expect(plain.hashValue != favorited.hashValue)
    }

    @Test("Vibes that differ only by a color are not equal")
    func colorsParticipateInIdentity() {
        var plain = PinVibe(id: 1, name: "Same")
        var withColor = plain
        withColor.colors = [hexColor()]

        #expect(plain != withColor)

        // The reverse direction: dropping the color again restores equality, which is what
        // makes `==` usable as a "did anything change" check rather than a one-way trip.
        plain.colors = [hexColor()]
        #expect(plain == withColor)
    }

    @Test("Equal vibes carry equal colors")
    func equalityIsStructural() {
        let a = PinVibe(id: 3, name: "V", isFavorite: true, colors: [hexColor(id: 9)])
        let b = PinVibe(id: 3, name: "V", isFavorite: true, colors: [hexColor(id: 9)])

        #expect(a == b)
        #expect(a.hashValue == b.hashValue)
    }

    // MARK: - PinVibeColor

    @Test("A hex color decodes its value as text and defaults alpha to opaque")
    func hexValueString() {
        let color = hexColor(hex: "#12AB34")

        #expect(color.valueString == "#12AB34")
        #expect(color.alpha == 255)
        #expect(color.type == VibeColorType.hex.rawValue)
    }

    @Test("An image payload round-trips byte-for-byte and has no text value")
    func imageValueIsOpaqueBytes() {
        // Leading bytes that are not valid UTF-8 — the PNG signature, in fact. A value that
        // only ever held `Data("...".utf8)` would pass a weaker test and still corrupt an
        // image, so the fixture is deliberately undecodable.
        let bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let color = PinVibeColor(
            name: "Photo",
            role: VibeColorRole.background.rawValue,
            type: VibeColorType.image.rawValue,
            value: bytes
        )

        #expect(color.value == bytes)
        #expect(color.valueString == nil)
    }

    @Test("An empty value has no text form and is not a crash")
    func emptyValue() {
        let color = PinVibeColor(
            name: "Unset",
            role: VibeColorRole.foreground.rawValue,
            type: VibeColorType.hex.rawValue,
            value: Data()
        )

        #expect(color.value.isEmpty)
        #expect(color.valueString == "")
    }

    @Test("Colors that differ only by role, type, value or alpha are not equal")
    func colorIdentity() {
        let base = hexColor()
        var otherRole = base
        var otherType = base
        var otherValue = base
        var otherAlpha = base

        otherRole.role = VibeColorRole.foreground.rawValue
        otherType.type = VibeColorType.image.rawValue
        otherValue.value = Data("#000000".utf8)
        otherAlpha.alpha = 128

        #expect(base != otherRole)
        #expect(base != otherType)
        #expect(base != otherValue)
        #expect(base != otherAlpha)
        #expect(base == hexColor())
    }

    // MARK: - Raw values are a storage contract

    @Test("VibeColorRole raw values are stable and contiguous from zero")
    func roleRawValuesAreStable() {
        // These numbers are written into the database as `PinVibeColor.role`. Renumbering a
        // case does not rename it, it repaints every stored vibe — so the order is pinned
        // here rather than left to `CaseIterable`, which follows declaration order silently.
        #expect(VibeColorRole.allCases.map(\.rawValue) == [
            0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14,
        ])
        #expect(VibeColorRole.background.rawValue == 0)
        #expect(VibeColorRole.accent.rawValue == 7)
        #expect(VibeColorRole.cardGradientBottom.rawValue == 14)
    }

    @Test("VibeColorType raw values are hex = 0 and image = 1")
    func typeRawValuesAreStable() {
        #expect(VibeColorType.hex.rawValue == 0)
        #expect(VibeColorType.image.rawValue == 1)
        #expect(VibeColorType.allCases == [.hex, .image])
    }

    // MARK: - PinCalendar.vibeId

    @Test("A calendar with no vibe carries the zero sentinel")
    func calendarVibeIdDefaultsToNone() {
        let calendar = PinCalendar(name: "C", year: 2026, numberOfColumns: 3)

        #expect(calendar.vibeId == 0)
    }

    @Test("A calendar's vibeId survives initialisation")
    func calendarVibeIdRoundTrips() {
        let calendar = PinCalendar(
            id: 7,
            name: "C",
            year: 2026,
            numberOfColumns: 3,
            isArchived: false,
            vibeId: 42
        )

        #expect(calendar.id == 7)
        #expect(calendar.vibeId == 42)
    }

    @Test("Two calendars that differ only by vibe are not equal")
    func calendarVibeIdParticipatesInIdentity() {
        let unassigned = PinCalendar(id: 1, name: "C", year: 2026, numberOfColumns: 3)
        var assigned = unassigned
        assigned.vibeId = 5

        #expect(unassigned != assigned)
        #expect(unassigned.hashValue != assigned.hashValue)
    }
}
