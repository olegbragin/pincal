//
//  VibeEntityPersistenceTests.swift
//  CorePersistenceTests
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import Testing
import ObjectBox
@testable import CorePersistence

/// Covers the two new entities and the one new column, at the store level.
///
/// The vibe's colors are linked by the scalar `PPVibeColor.vibeId` rather than a relation,
/// so the thing worth proving is that the link actually retrieves: a query on the column
/// has to return one vibe's colors and no other's. A test that only read a color back by
/// id would pass even if the column were never written.
///
/// The calendar side is here for a different reason: `saveCalendar` rebuilds the row from
/// `CalendarDataSource`, which carries no vibe, so the column is easy to clear by accident.
/// That regression is silent — the calendar simply loses its colors on the next rename —
/// which is exactly the kind of thing that needs a test rather than a reader.
struct VibeEntityPersistenceTests {
    // MARK: - Helpers

    private func makeStore() throws -> Store {
        try ObjectBoxFactory.makeInMemoryStore(named: "vibe-entities-\(UUID().uuidString)")
    }

    private func colors(ofVibe vibeId: Int64, in store: Store) throws -> [PPVibeColor] {
        try store.box(for: PPVibeColor.self)
            .query { PPVibeColor.vibeId == vibeId }
            .build()
            .find()
    }

    private func putVibe(_ name: String, isFavorite: Bool = false, in store: Store) throws -> Int64 {
        try Int64(store.box(for: PPVibe.self).put(PPVibe(name: name, isFavorite: isFavorite)))
    }

    // MARK: - PPVibe

    @Test("A vibe round-trips with its name and favorite flag")
    func vibeRoundTrips() throws {
        let store = try makeStore()
        defer { store.close() }

        let id = try putVibe("Midnight", isFavorite: true, in: store)

        let reloaded = try store.box(for: PPVibe.self).get(UInt64(id))
        #expect(reloaded?.name == "Midnight")
        #expect(reloaded?.isFavorite == true)
    }

    @Test("A vibe saved without a favorite flag comes back not favorite")
    func favoriteDefaultsToFalse() throws {
        let store = try makeStore()
        defer { store.close() }

        let id = try putVibe("Plain", in: store)

        #expect(try store.box(for: PPVibe.self).get(UInt64(id))?.isFavorite == false)
    }

    // MARK: - PPVibeColor

    @Test("Colors are retrieved by their vibeId, and no other vibe's colors come with them")
    func colorsAreScopedByVibeId() throws {
        let store = try makeStore()
        defer { store.close() }

        let colorBox = store.box(for: PPVibeColor.self)
        let first = try putVibe("First", in: store)
        let second = try putVibe("Second", in: store)

        try colorBox.put(PPVibeColor(vibeId: first, name: "Accent", role: 7, type: 0, value: Data("#FF0000".utf8)))
        try colorBox.put(PPVibeColor(vibeId: first, name: "Background", role: 0, type: 0, value: Data("#FFFFFF".utf8)))
        try colorBox.put(PPVibeColor(vibeId: second, name: "Accent", role: 7, type: 0, value: Data("#00FF00".utf8)))

        let firstColors = try colors(ofVibe: first, in: store)
        #expect(firstColors.count == 2)
        #expect(Set(firstColors.map(\.name)) == ["Accent", "Background"])
        #expect(firstColors.allSatisfy { $0.vibeId == first })

        let secondColors = try colors(ofVibe: second, in: store)
        #expect(secondColors.count == 1)
        #expect(secondColors.first?.valueString == "#00FF00")
    }

    @Test("A color round-trips its scalars and its raw bytes")
    func colorRoundTrips() throws {
        let store = try makeStore()
        defer { store.close() }

        let vibeId = try putVibe("Bytes", in: store)
        let box = store.box(for: PPVibeColor.self)
        let id = try box.put(
            PPVibeColor(
                vibeId: vibeId,
                name: "Accent",
                role: 7,
                type: 0,
                value: Data("#12AB34".utf8),
                alpha: 128
            )
        )

        let reloaded = try box.get(id)
        #expect(reloaded?.vibeId == vibeId)
        #expect(reloaded?.name == "Accent")
        #expect(reloaded?.role == 7)
        #expect(reloaded?.type == 0)
        #expect(reloaded?.alpha == 128)
        #expect(reloaded?.value == Data("#12AB34".utf8))
    }

    @Test("An image payload round-trips byte-for-byte")
    func imageBytesRoundTrip() throws {
        let store = try makeStore()
        defer { store.close() }

        // A truncated PNG signature: the leading 0x89 is not valid UTF-8, so a store that
        // passed the value through a string would corrupt this and pass a hex-only test.
        let bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0xFF, 0x1A, 0x0A])
        let vibeId = try putVibe("Image", in: store)
        let box = store.box(for: PPVibeColor.self)
        let id = try box.put(
            PPVibeColor(vibeId: vibeId, name: "Photo", role: 0, type: 1, value: bytes)
        )

        #expect(try box.get(id)?.value == bytes)
    }

    @Test("A color with no value stores an empty payload rather than failing")
    func emptyValueRoundTrips() throws {
        let store = try makeStore()
        defer { store.close() }

        let vibeId = try putVibe("Empty", in: store)
        let box = store.box(for: PPVibeColor.self)
        let id = try box.put(PPVibeColor(vibeId: vibeId, name: "Unset", role: 3, type: 0, value: Data()))

        #expect(try box.get(id)?.value.isEmpty == true)
        #expect(try box.get(id)?.alpha == 255)
    }

    @Test("Role and type numbers this build has no case for survive a round-trip")
    func unknownRoleAndTypeArePreserved() throws {
        let store = try makeStore()
        defer { store.close() }

        // The store keeps raw ints precisely so a newer build's role does not fail an older
        // one's load. Without this, decoding to an enum on read would be a forced choice and
        // the usual answer — a default case — would silently repaint the color.
        let vibeId = try putVibe("Future", in: store)
        let box = store.box(for: PPVibeColor.self)
        let id = try box.put(PPVibeColor(vibeId: vibeId, name: "Future", role: 99, type: 42, value: Data([0x01])))

        let reloaded = try box.get(id)
        #expect(reloaded?.role == 99)
        #expect(reloaded?.type == 42)
    }

    // MARK: - PPCalendar.vibeId

    @Test("A calendar saved without a vibe carries the zero sentinel")
    func newCalendarHasNoVibe() async throws {
        let store = try makeStore()
        defer { store.close() }

        let storage = ObjectBoxCalendarStorage(store: store)
        let calendar = try await storage.createCalendar(name: "Unvibed", year: 2026, numberOfColumns: 3)

        let persisted = try store.box(for: PPCalendar.self).get(UInt64(calendar.id))
        #expect(persisted?.vibeId == 0)
    }

    @Test("Saving a calendar keeps the vibe it was assigned")
    func saveCalendarPreservesVibeAssignment() async throws {
        let store = try makeStore()
        defer { store.close() }

        let storage = ObjectBoxCalendarStorage(store: store)
        let calendar = try await storage.createCalendar(name: "Vibed", year: 2026, numberOfColumns: 3)
        let vibeId = try putVibe("Midnight", in: store)

        // `assignVibe` is the eventual writer of this column; until it exists, the store is
        // the only way to put a calendar in the assigned state this test needs.
        let calendarBox = store.box(for: PPCalendar.self)
        guard let row = try calendarBox.get(UInt64(calendar.id)) else {
            Issue.record("calendar row missing after create")
            return
        }
        row.vibeId = vibeId
        try calendarBox.put(row)

        let existing = try await storage.getCalendar(id: calendar.id)
        var renamed = try #require(existing)
        renamed.name = "Renamed"
        try await storage.saveCalendar(renamed)

        let after = try calendarBox.get(UInt64(calendar.id))
        #expect(after?.name == "Renamed")
        #expect(after?.vibeId == vibeId)
    }

    @Test("Deleting a vibe leaves its colors, which is why the storage layer deletes them")
    func deletingAVibeDoesNotCascade() throws {
        let store = try makeStore()
        defer { store.close() }

        // Pins the trade the scalar link makes: there is no relation to cascade, so removing
        // a vibe row leaves its colors behind. `VibePersisting.deleteVibe` is responsible for
        // the second step, and this test is what will notice if that step is ever dropped —
        // it asserts the orphans exist, so the cleanup is a deliberate deletion rather than
        // something the store does invisibly.
        let vibeId = try putVibe("Doomed", in: store)
        let colorBox = store.box(for: PPVibeColor.self)
        try colorBox.put(PPVibeColor(vibeId: vibeId, name: "Accent", role: 7, type: 0, value: Data("#FF0000".utf8)))

        try store.box(for: PPVibe.self).remove(UInt64(vibeId))

        #expect(try colors(ofVibe: vibeId, in: store).count == 1)
        #expect(try store.box(for: PPVibe.self).get(UInt64(vibeId)) == nil)
    }
}

private extension PPVibeColor {
    /// The stored value as text, for assertions that read a hex color.
    ///
    /// Test-local on purpose: the entity deliberately has no such helper, because nothing in
    /// the storage layer should be interpreting the bytes.
    var valueString: String? {
        String(data: value, encoding: .utf8)
    }
}
