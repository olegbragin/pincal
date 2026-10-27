//
//  VibePersistingConformanceTests.swift
//  CorePersistenceTests
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import Testing
import CoreDomain
@testable import CorePersistence

/// Covers `ObjectBoxCalendarStorage` as a `VibePersisting`, end to end.
///
/// `VibeEntityPersistenceTests` already pins the two entities at box level — that the scalar
/// `PPVibeColor.vibeId` link retrieves and that a calendar's column survives `saveCalendar`. What
/// it cannot show is the *conformance*: the mapping between `PP*` rows and `PinVibe` values, the
/// transactional cascade on save, and the two cleanup steps on delete. Those are the parts a
/// screen can lose without any box-level test noticing, because each row on its own still looks
/// right.
///
/// Every test stands up a real in-memory store and drives the storage type only — no box is
/// touched directly, so a change to how the conformance is written cannot be papered over by the
/// test reaching around it.
struct VibePersistingConformanceTests {
    // MARK: - Helpers

    private func makeStorage() throws -> ObjectBoxCalendarStorage {
        try ObjectBoxCalendarStorage(
            store: ObjectBoxFactory.makeInMemoryStore(named: "vibe-persisting-\(UUID().uuidString)")
        )
    }

    private func hex(
        id: Int64 = 0,
        name: String = "Accent",
        role: VibeColorRole = .accent,
        hex: String = "#FF00AA",
        alpha: Int = 255
    ) -> PinVibeColor {
        PinVibeColor(
            id: id,
            name: name,
            role: role.rawValue,
            type: VibeColorType.hex.rawValue,
            value: Data(hex.utf8),
            alpha: alpha
        )
    }

    // MARK: - Reads

    @Test("A saved vibe comes back with its name, favorite flag and colors")
    func saveAndReadBack() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let id = try await storage.saveVibe(
            PinVibe(name: "Midnight", isFavorite: true, colors: [hex(role: .background), hex()])
        )

        let reloaded = try #require(try await storage.vibe(id: id))
        #expect(reloaded.id == id)
        #expect(reloaded.name == "Midnight")
        #expect(reloaded.isFavorite)
        #expect(reloaded.colors.count == 2)
        #expect(reloaded.colors.map(\.role) == [VibeColorRole.background.rawValue, VibeColorRole.accent.rawValue])
    }

    @Test("vibes() returns every vibe, each with only its own colors")
    func vibesAreScopedByOwner() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let first = try await storage.saveVibe(PinVibe(name: "First", colors: [hex(name: "A"), hex(name: "B")]))
        let second = try await storage.saveVibe(PinVibe(name: "Second", colors: [hex(name: "C")]))

        let all = try await storage.vibes()
        #expect(all.map(\.id) == [first, second])
        #expect(all.map(\.name) == ["First", "Second"])
        // The assertion that matters: a conformance that read every color row and attached the
        // lot to each vibe would pass a count-of-vibes check and fail here.
        #expect(all[0].colors.map(\.name) == ["A", "B"])
        #expect(all[1].colors.map(\.name) == ["C"])
    }

    @Test("A vibe that does not exist reads as nil, and so does the zero sentinel")
    func missingVibeReadsAsNil() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        #expect(try await storage.vibe(id: 404) == nil)
        // `0` is "no vibe" above this layer, and ObjectBox *throws* for an id of 0 — so a
        // conformance that passed it through would turn "no vibe assigned" into a failed read.
        #expect(try await storage.vibe(id: 0) == nil)
    }

    @Test("Raw bytes survive the mapping, including payloads that are not UTF-8")
    func imageBytesSurviveMapping() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        // Truncated PNG signature: leading 0x89 is not valid UTF-8, so a conformance that
        // routed the value through a string would corrupt this and still pass a hex-only test.
        let bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0xFF])
        let id = try await storage.saveVibe(
            PinVibe(
                name: "Image",
                colors: [
                    PinVibeColor(
                        name: "Photo",
                        role: VibeColorRole.background.rawValue,
                        type: VibeColorType.image.rawValue,
                        value: bytes
                    ),
                ]
            )
        )

        let reloaded = try #require(try await storage.vibe(id: id))
        #expect(reloaded.colors.first?.value == bytes)
        #expect(reloaded.colors.first?.valueString == nil)
    }

    @Test("Role and type numbers this build has no case for survive the round-trip")
    func unknownRoleAndTypeSurvive() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let id = try await storage.saveVibe(
            PinVibe(
                name: "Future",
                colors: [PinVibeColor(name: "Future", role: 99, type: 42, value: Data([0x01]))]
            )
        )

        let reloaded = try #require(try await storage.vibe(id: id))
        #expect(reloaded.colors.first?.role == 99)
        #expect(reloaded.colors.first?.type == 42)
    }

    // MARK: - saveVibe

    @Test("Saving a new vibe assigns ids to the vibe and to every color")
    func newVibeGetsAssignedIds() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let vibeID = try await storage.saveVibe(PinVibe(name: "New", colors: [hex(), hex(name: "Second")]))

        #expect(vibeID != 0)
        let reloaded = try #require(try await storage.vibe(id: vibeID))
        #expect(reloaded.colors.allSatisfy { $0.id != 0 })
        #expect(Set(reloaded.colors.map(\.id)).count == 2)
    }

    @Test("Saving an existing vibe updates the row it was given rather than creating another")
    func saveUpdatesInPlace() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let id = try await storage.saveVibe(PinVibe(name: "Before", isFavorite: false))
        try await storage.saveVibe(PinVibe(id: id, name: "After", isFavorite: true))

        #expect(try await storage.vibes().count == 1)
        let reloaded = try #require(try await storage.vibe(id: id))
        #expect(reloaded.name == "After")
        #expect(reloaded.isFavorite)
    }

    @Test("A color absent from the saved set is deleted, and a new one is inserted")
    func colorsAreReconciledBySave() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let id = try await storage.saveVibe(PinVibe(name: "V", colors: [hex(name: "Keep"), hex(name: "Drop")]))
        var vibe = try #require(try await storage.vibe(id: id))
        let kept = try #require(vibe.colors.first { $0.name == "Keep" })
        let dropped = try #require(vibe.colors.first { $0.name == "Drop" })

        vibe.colors = [kept, hex(name: "Added")]
        try await storage.saveVibe(vibe)

        let reloaded = try #require(try await storage.vibe(id: id))
        #expect(reloaded.colors.map(\.name) == ["Keep", "Added"])
        // The survivor keeps its id — a save that deleted and re-inserted the whole list would
        // pass the names check above and still churn every primary key.
        #expect(reloaded.colors.first?.id == kept.id)
        #expect(!reloaded.colors.contains { $0.id == dropped.id })
    }

    @Test("Deleting every color and saving leaves the vibe with none")
    func colorsCanAllBeDeleted() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let id = try await storage.saveVibe(PinVibe(name: "Emptying", colors: [hex(), hex(name: "Two")]))
        var vibe = try #require(try await storage.vibe(id: id))
        vibe.colors = []
        try await storage.saveVibe(vibe)

        #expect(try await storage.vibe(id: id)?.colors.isEmpty == true)
    }

    @Test("Saving a vibe whose row is gone throws instead of creating a row under that id")
    func savingAMissingVibeThrows() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        // `put` with an unused id would happily create a row, which is exactly the silent
        // resurrection this refuses: the caller said the vibe exists.
        await #expect(throws: StorageError.vibeMissing(id: 999)) {
            try await storage.saveVibe(PinVibe(id: 999, name: "Ghost"))
        }
    }

    @Test("Saving a color whose row is gone throws instead of inserting it under that id")
    func savingAMissingColorThrows() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let id = try await storage.saveVibe(PinVibe(name: "V", colors: [hex(id: 0)]))
        var vibe = try #require(try await storage.vibe(id: id))
        vibe.colors = [hex(id: 424_242, name: "Ghost")]

        await #expect(throws: StorageError.vibeColorMissing(id: 424_242)) {
            try await storage.saveVibe(vibe)
        }
        // The transaction rolled back: a half-applied save would have deleted the real color
        // first and then thrown, leaving the vibe empty.
        #expect(try await storage.vibe(id: id)?.colors.count == 1)
    }

    @Test("A color that still belongs to another vibe is moved, not duplicated")
    func colorIsReassignedToTheSavingVibe() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let source = try await storage.saveVibe(PinVibe(name: "Source", colors: [hex(name: "Shared")]))
        var donor = try #require(try await storage.vibe(id: source))
        let shared = try #require(donor.colors.first)

        let target = try await storage.saveVibe(PinVibe(name: "Target"))
        var receiver = try #require(try await storage.vibe(id: target))
        receiver.colors = [shared]
        try await storage.saveVibe(receiver)

        // The cascade sets `vibeId` from the id the store assigned, so the row follows the
        // color into its new owner and no second copy appears.
        donor = try #require(try await storage.vibe(id: source))
        #expect(donor.colors.isEmpty)
        #expect(try await storage.vibe(id: target)?.colors.map(\.name) == ["Shared"])
    }

    // MARK: - deleteVibe

    @Test("Deleting a vibe deletes its colors too")
    func deleteRemovesColors() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let id = try await storage.saveVibe(PinVibe(name: "Doomed", colors: [hex(), hex(name: "Two")]))
        let survivor = try await storage.saveVibe(PinVibe(name: "Other", colors: [hex(name: "Keep")]))

        try await storage.deleteVibe(id: id)

        #expect(try await storage.vibe(id: id) == nil)
        // No orphans reachable by no screen: a vibe deleted with its colors left behind grows a
        // table nobody ever reads again.
        #expect(try await storage.vibes().map(\.id) == [survivor])
        #expect(try await storage.vibe(id: survivor)?.colors.count == 1)
    }

    @Test("Deleting a vibe clears every calendar that pointed at it")
    func deleteClearsCalendarAssignments() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let vibeID = try await storage.saveVibe(PinVibe(name: "Doomed"))
        let calendar = try await storage.createCalendar(name: "Painted", year: 2026, numberOfColumns: 3)
        try await storage.assignVibe(vibeID: vibeID, toCalendar: calendar.id)

        try await storage.deleteVibe(id: vibeID)

        let row = try #require(try await storage.getCalendar(id: calendar.id))
        // A stale id is not harmless: the calendar would resolve to nothing and render
        // unthemed, and `PinCalendar.vibeId` would keep naming a vibe that cannot be opened.
        #expect(row.vibeId == 0)
        #expect(try await storage.vibeForCalendar(calendarID: calendar.id) == nil)
    }

    @Test("Deleting a vibe that is already gone is harmless")
    func deletingAMissingVibeIsHarmless() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        try await storage.deleteVibe(id: 404)
        try await storage.deleteVibe(id: 0)
    }

    // MARK: - Assignments

    @Test("A calendar with no vibe answers nil rather than throwing")
    func unassignedCalendarHasNoVibe() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let calendar = try await storage.createCalendar(name: "Plain", year: 2026, numberOfColumns: 3)

        #expect(try await storage.vibeForCalendar(calendarID: calendar.id) == nil)
        // Missing calendar as well: the read is asked about a row that is not there, and `nil`
        // is the honest answer for "paints nothing".
        #expect(try await storage.vibeForCalendar(calendarID: 404) == nil)
    }

    @Test("An assigned vibe is what the calendar reads back")
    func assignIsReadBack() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let vibeID = try await storage.saveVibe(PinVibe(name: "Assigned", colors: [hex(hex: "#123456")]))
        let calendar = try await storage.createCalendar(name: "Painted", year: 2026, numberOfColumns: 3)

        try await storage.assignVibe(vibeID: vibeID, toCalendar: calendar.id)

        let painted = try #require(try await storage.vibeForCalendar(calendarID: calendar.id))
        #expect(painted.id == vibeID)
        #expect(painted.colors.first?.valueString == "#123456")
    }

    @Test("Assigning a second vibe replaces the first — a calendar holds one")
    func assignReplaces() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let first = try await storage.saveVibe(PinVibe(name: "First"))
        let second = try await storage.saveVibe(PinVibe(name: "Second"))
        let calendar = try await storage.createCalendar(name: "Painted", year: 2026, numberOfColumns: 3)

        try await storage.assignVibe(vibeID: first, toCalendar: calendar.id)
        try await storage.assignVibe(vibeID: second, toCalendar: calendar.id)

        #expect(try await storage.vibeForCalendar(calendarID: calendar.id)?.id == second)
    }

    @Test("Assigning nil unassigns the calendar")
    func assignNilClears() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let vibeID = try await storage.saveVibe(PinVibe(name: "Doomed"))
        let calendar = try await storage.createCalendar(name: "Painted", year: 2026, numberOfColumns: 3)
        try await storage.assignVibe(vibeID: vibeID, toCalendar: calendar.id)

        try await storage.assignVibe(vibeID: nil, toCalendar: calendar.id)

        #expect(try await storage.getCalendar(id: calendar.id)?.vibeId == 0)
        #expect(try await storage.vibeForCalendar(calendarID: calendar.id) == nil)
    }

    @Test("Assigning a vibe that does not exist throws and leaves the calendar alone")
    func assignMissingVibeThrows() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let calendar = try await storage.createCalendar(name: "Painted", year: 2026, numberOfColumns: 3)

        await #expect(throws: StorageError.vibeMissing(id: 404)) {
            try await storage.assignVibe(vibeID: 404, toCalendar: calendar.id)
        }
        // A dangling pointer is the one outcome worth refusing, and it must not be partial.
        #expect(try await storage.getCalendar(id: calendar.id)?.vibeId == 0)
    }

    @Test("Assigning to a calendar that does not exist is a no-op, like archiving one")
    func assignToMissingCalendarIsANoOp() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let vibeID = try await storage.saveVibe(PinVibe(name: "Any"))

        try await storage.assignVibe(vibeID: vibeID, toCalendar: 404)
    }

    // MARK: - Interaction with the calendar save path

    @Test("A vibe assigned through the protocol survives the DTO path, not just the column")
    func assignmentReachesTheDataSource() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let vibeID = try await storage.saveVibe(PinVibe(name: "Assigned"))
        let calendar = try await storage.createCalendar(name: "Painted", year: 2026, numberOfColumns: 3)
        try await storage.assignVibe(vibeID: vibeID, toCalendar: calendar.id)

        // The field a feature package can see: `PinCalendar.vibeId` is mapped from this struct,
        // so a DTO that dropped the column would make the assignment invisible above storage
        // however correctly the row was written.
        #expect(try await storage.getCalendar(id: calendar.id)?.vibeId == vibeID)
        #expect(try await storage.getAllCalendars().first { $0.id == calendar.id }?.vibeId == vibeID)
    }

    @Test("Saving the calendar itself does not unassign the vibe")
    func saveCalendarKeepsTheAssignment() async throws {
        let storage = try makeStorage()
        defer { storage.close() }

        let vibeID = try await storage.saveVibe(PinVibe(name: "Assigned"))
        let calendar = try await storage.createCalendar(name: "Painted", year: 2026, numberOfColumns: 3)
        try await storage.assignVibe(vibeID: vibeID, toCalendar: calendar.id)

        var dto = try #require(try await storage.getCalendar(id: calendar.id))
        dto.name = "Renamed"
        dto.numberOfColumns = 5
        try await storage.saveCalendar(dto)

        let after = try #require(try await storage.getCalendar(id: calendar.id))
        #expect(after.name == "Renamed")
        #expect(after.vibeId == vibeID)
    }
}
