//
//  ObjectBoxCalendarStorage.swift
//  USkateAppV2
//
//  Created by Oleg Bragin on 15.02.2026.
//

import Foundation
import CoreDomain

@preconcurrency import ObjectBox

public class ObjectBoxCalendarStorage: CalendarRepository, VibePersisting, @unchecked Sendable {
    private nonisolated(unsafe) let store: Store
    private nonisolated(unsafe) let calendarEntityBox: Box<PPCalendar>
    private nonisolated(unsafe) let eventEntityBox: Box<PPEvent>
    private nonisolated(unsafe) let vibeEntityBox: Box<PPVibe>
    private nonisolated(unsafe) let vibeColorEntityBox: Box<PPVibeColor>

    public init(store: Store) {
        self.store = store
        self.calendarEntityBox = store.box(for: PPCalendar.self)
        self.eventEntityBox = store.box(for: PPEvent.self)
        self.vibeEntityBox = store.box(for: PPVibe.self)
        self.vibeColorEntityBox = store.box(for: PPVibeColor.self)
    }

    public func getCalendar(id: Int64) async throws -> CalendarDataSource? {
        try CalendarDataSource(calendarEntityBox.get(id))
    }

    @discardableResult
    public func saveCalendar(_ calendar: CalendarDataSource) async throws -> Int64 {
        do {
            // One transaction for the whole save.
            //
            // This is read-modify-write with a destructive step in the middle: it reads the
            // existing batches, **deletes** every batch absent from `calendar.eventBatches`
            // (cascading to that batch's events), then re-inserts everything. Outside a
            // transaction those phases are three separate commits, so a throw from any of them
            // leaves the calendar half-deleted and permanently lossy — and because the delete
            // runs first, it is the *earlier* phases that destroy data when a later one fails.
            //
            // That is not hypothetical: the relation-ordering comment below records a past
            // incident where `applyToDb()` threw and "silently emptied every event from the
            // batch". A transaction turns that class of failure into no change at all.
            //
            // `runInTransaction` rethrows, so the `catch` below still reports it.
            return try store.runInTransaction {
                // The vibe assignment is a column on the calendar row, and the row is
                // rebuilt here from `CalendarDataSource`. The DTO does now carry the column —
                // `vibeId` is mapped so a `PinCalendar` can be told which vibe it wears — but
                // this write still ignores it, deliberately. `assignVibe` is the only writer of
                // the column, and honouring the DTO here would give it a second one: any caller
                // that assembled a calendar from domain values (where nothing sets `vibeId` on a
                // save path) would silently write `0`. Carrying the stored value through is what
                // keeps a rename or a column-count change from unassigning the vibe.
                //
                // Guarded on `id > 0` rather than on `get` returning nil: the box **throws**
                // "Illegal ID value: 0" for a new calendar, which is why an unguarded read
                // here would turn every create into a failed save.
                let assignedVibeId = calendar.id > 0
                    ? try calendarEntityBox.get(calendar.id)?.vibeId ?? 0
                    : 0
                let calendarid = try calendarEntityBox.put(
                    .init(
                        id: UInt64(calendar.id),
                        name: calendar.name,
                        year: calendar.year,
                        numberOfColumns: calendar.numberOfColumns,
                        isArchived: calendar.isArchived,
                        vibeId: assignedVibeId
                    )
                )
                guard let ppcalendar = try calendarEntityBox.get(calendarid) else { return -1 }

                let batchEntityBox = store.box(for: PPEventBatch.self)

                let desiredBatchIDs = Set(calendar.eventBatches.map(\.id))
                let orphanedBatches = ppcalendar.eventBatches.filter { !desiredBatchIDs.contains(Int64($0.id)) }
                for oldBatch in orphanedBatches {
                    let eventIDsToRemove = oldBatch.events.map(\.id)
                    try batchEntityBox.remove(oldBatch)
                    try eventEntityBox.remove(eventIDsToRemove)
                }

                for batch in calendar.eventBatches {
                    let ppBatch: PPEventBatch
                    if batch.id == 0 {
                        // Genuinely new — `id == 0` is what a batch that has never been
                        // persisted carries, and this is the only legitimate reason to build one.
                        ppBatch = PPEventBatch()
                    } else {
                        // **Throws** if the lookup fails, rather than falling back to a new
                        // `PPEventBatch()`.
                        //
                        // The old `try?` here fell through to the `else` on *any* error, and
                        // that was reached after the destructive delete phase above had already
                        // run. So a transient read failure produced a brand-new row with the
                        // batch's own id, which either collided with the primary key or — more
                        // likely — duplicated it and orphaned the original, with the calendar
                        // left pointing at rows the caller never wrote.
                        //
                        // Throwing rolls the transaction back, which is the only safe answer:
                        // the whole operation is read-modify-write and there is no partial version
                        // of it that is better than not doing it.
                        guard let existing = try batchEntityBox.get(UInt64(batch.id)) else {
                            throw StorageError.batchMissing(id: batch.id)
                        }
                        ppBatch = existing
                    }
                    ppBatch.title = batch.name
                    ppBatch.color = batch.colorName
                    ppBatch.date = batch.date
                    try batchEntityBox.put(ppBatch)

                    let oldEventIDs = Set(ppBatch.events.map(\.id))

                    let ppevents = batch.events.map { event in
                        PPEvent(id: UInt64(event.id), name: event.name, color: event.color, date: event.date)
                    }
                    // Persist the events first and keep the ids the store assigned,
                    // so the relation is wired to real rows.
                    for event in ppevents {
                        event.id = try eventEntityBox.put(event)
                    }

                    // Wire the relation to the persisted rows BEFORE deleting events
                    // that are no longer referenced. Deleting the entity first leaves
                    // a dangling relation row and `applyToDb()` then fails with
                    // "Could not remove relation data", which silently emptied every
                    // event from the batch.
                    ppBatch.events.replace(ppevents)
                    try ppBatch.events.applyToDb()

                    let newEventIDs = Set(ppevents.map(\.id))
                    for removedID in oldEventIDs.subtracting(newEventIDs) {
                        try eventEntityBox.remove(removedID)
                    }

                    if !ppcalendar.eventBatches.contains(where: { $0.id == ppBatch.id }) {
                        ppcalendar.eventBatches.append(ppBatch)
                    }
                }

                ppcalendar.events.removeAll()
                try ppcalendar.eventBatches.applyToDb()
                try ppcalendar.events.applyToDb()
                return Int64(ppcalendar.id)
            }
        } catch {
            #if DEBUG
                print("[ObjectBoxCalendarStorage] write failed: \(error).")
            #endif
            throw error
        }
    }

    public func removeEvents(_ eventIds: [Int64], calendarId: Int64) async throws {
        // Same reason as `saveCalendar`: rewrites relations across several boxes, so a partial
        // failure would leave batch relations and event rows disagreeing. One transaction makes
        // it all-or-nothing. No `do`/`catch` here to re-indent around — the throws propagate
        // straight out of `runInTransaction` to the caller.
        try store.runInTransaction {
            guard let calendar = try calendarEntityBox.get(calendarId) else { return }
            for batch in calendar.eventBatches {
                batch.events.removeAll(where: {
                    eventIds.contains(Int64($0.id))
                })
                try batch.events.applyToDb()
            }
            calendar.events.removeAll(where: {
                eventIds.contains(Int64($0.id))
            })
            try calendar.events.applyToDb()
            try eventIds.forEach {
                try eventEntityBox.remove($0)
            }
        }
    }

    @discardableResult
    public func deleteCalendar(_ calendarId: Int64) async throws -> Int64 {
        guard try calendarEntityBox.contains(UInt64(calendarId)) else { return 0 }
        return try Int64(
            calendarEntityBox.remove(calendarId)
        )
    }

    public func getAllCalendars() async throws -> [CalendarDataSource] {
        try calendarEntityBox.all().compactMap {
            CalendarDataSource($0)
        }
    }

    public func getActiveCalendars() async throws -> [CalendarDataSource] {
        do {
            return try calendarEntityBox.query { PPCalendar.isArchived == false }
                .build().find().compactMap { CalendarDataSource($0) }
        } catch {
            #if DEBUG
                print("[ObjectBoxCalendarStorage] getActiveCalendars query failed: \(error). Falling back to getAllCalendars.")
            #endif
            return try await getAllCalendars().filter { !$0.isArchived }
        }
    }

    public func getArchivedCalendars() async throws -> [CalendarDataSource] {
        do {
            return try calendarEntityBox.query { PPCalendar.isArchived == true }
                .build().find().compactMap { CalendarDataSource($0) }
        } catch {
            #if DEBUG
                print("[ObjectBoxCalendarStorage] getArchivedCalendars query failed: \(error). Falling back to getAllCalendars.")
            #endif
            return try await getAllCalendars().filter { $0.isArchived }
        }
    }

    public func archiveCalendar(_ calendarId: Int64) async throws {
        guard let cal = try calendarEntityBox.get(calendarId) else { return }
        cal.isArchived = true
        try calendarEntityBox.put(cal)
    }

    public func restoreCalendar(_ calendarId: Int64) async throws {
        guard let cal = try calendarEntityBox.get(calendarId) else { return }
        cal.isArchived = false
        try calendarEntityBox.put(cal)
    }

    // MARK: - VibePersisting

    /// Every vibe with its colors attached.
    ///
    /// Two box reads rather than one per vibe. The colors are read whole and grouped in memory,
    /// because the link is a scalar column: querying per vibe would be an N+1 over a table that
    /// is a handful of rows in total, and the grouping keeps the *number of transactions* at
    /// one, which is the property that matters here.
    ///
    /// Sorted by id at both levels so two reads of an unchanged store return the same order. The
    /// editor draws colors in the order it gets them, and a store whose order drifted between
    /// reads would move rows under the user's finger.
    public func vibes() async throws -> [PinVibe] {
        let vibeRows = try vibeEntityBox.all()
        let colorsByVibe = try Dictionary(
            grouping: vibeColorEntityBox.all().filter { $0.vibeId > 0 },
            by: \.vibeId
        )
        return vibeRows.sorted { $0.id < $1.id }.map { row in
            pinVibe(row, colors: (colorsByVibe[Int64(row.id)] ?? []).sorted { $0.id < $1.id })
        }
    }

    public func vibe(id: Int64) async throws -> PinVibe? {
        try pinVibe(id: id)
    }

    /// Saves the vibe and cascades its colors, in one transaction.
    ///
    /// The cascade is three plain box operations rather than a `ToMany` rewrite — that rewrite is
    /// what once threw "Could not remove relation data" in `saveCalendar` and emptied a batch —
    /// and it has to be one transaction because the delete phase runs *before* the insert phase:
    /// a throw in the middle would leave the vibe with fewer colors than the caller handed in.
    ///
    /// `color.vibeId` is set from the id the store assigned, never from the input, so a color
    /// copied from another vibe by id is moved rather than duplicated.
    @discardableResult
    public func saveVibe(_ vibe: PinVibe) async throws -> Int64 {
        do {
            return try store.runInTransaction {
                let row: PPVibe
                if vibe.id == 0 {
                    row = PPVibe()
                } else {
                    guard let existing = try vibeEntityBox.get(UInt64(vibe.id)) else {
                        throw StorageError.vibeMissing(id: vibe.id)
                    }
                    row = existing
                }
                row.name = vibe.name
                row.isFavorite = vibe.isFavorite
                let vibeID = try Int64(vibeEntityBox.put(row))

                // Colors absent from the input are deleted. `id == 0` in the input means "new" —
                // the same convention as a batch — so a color that was never persisted is
                // inserted instead of being mistaken for one that has to exist.
                let keptColorIDs = Set(vibe.colors.map(\.id).filter { $0 > 0 })
                for stored in try colors(ofVibe: vibeID) where !keptColorIDs.contains(Int64(stored.id)) {
                    _ = try vibeColorEntityBox.remove(stored.id)
                }

                for color in vibe.colors {
                    let colorRow: PPVibeColor
                    if color.id == 0 {
                        colorRow = PPVibeColor()
                    } else {
                        // Throws rather than inserting under the id it was given: a
                        // `put` with an unused id creates a row, which would silently
                        // resurrect a color the store has no record of — including one this
                        // same save just decided to delete.
                        guard let existing = try vibeColorEntityBox.get(UInt64(color.id)) else {
                            throw StorageError.vibeColorMissing(id: color.id)
                        }
                        colorRow = existing
                    }
                    colorRow.vibeId = vibeID
                    colorRow.name = color.name
                    colorRow.role = color.role
                    colorRow.type = color.type
                    colorRow.value = color.value
                    colorRow.alpha = color.alpha
                    try vibeColorEntityBox.put(colorRow)
                }
                return vibeID
            }
        } catch {
            #if DEBUG
                print("[ObjectBoxCalendarStorage] vibe write failed: \(error).")
            #endif
            throw error
        }
    }

    /// Deletes the vibe, its colors, and every calendar's pointer at it.
    ///
    /// Three steps because the schema makes them three: colors are separate rows with no
    /// relation to cascade, and a calendar holds the vibe as a scalar id that nothing
    /// invalidates. A missing third step would leave calendars painted with a vibe no screen can
    /// reach — they would resolve to `nil` and render as unthemed, with the stale id still in the
    /// row and still reported by `PinCalendar.vibeId`.
    ///
    /// A missing vibe is not an error: this is reachable from a delete button, and the honest
    /// answer to "delete the thing that is already gone" is that it is gone.
    public func deleteVibe(id: Int64) async throws {
        guard id > 0 else { return }
        try store.runInTransaction {
            for color in try colors(ofVibe: id) {
                _ = try vibeColorEntityBox.remove(color.id)
            }
            // Read first, then mutate: a trailing closure inside a `for … in` head is
            // confusable with the loop body, and the compiler says so.
            let painted = try calendarEntityBox.query { PPCalendar.vibeId == id }.build().find()
            for calendar in painted {
                calendar.vibeId = 0
                try calendarEntityBox.put(calendar)
            }
            _ = try vibeEntityBox.remove(UInt64(id))
        }
    }

    /// The vibe a calendar is painted with.
    ///
    /// Two reads rather than one: the calendar row holds an id, and the colors live under the
    /// vibe. A calendar pointing at a vibe that no longer exists answers `nil` — the alternative
    /// is a `PinVibe` with no colors, which reads as a vibe the user emptied rather than one that
    /// was deleted.
    public func vibeForCalendar(calendarID: Int64) async throws -> PinVibe? {
        guard calendarID > 0, let calendar = try calendarEntityBox.get(UInt64(calendarID)) else {
            return nil
        }
        return try pinVibe(id: calendar.vibeId)
    }

    /// Points a calendar at a vibe, or clears it with `nil`.
    ///
    /// The vibe is checked to exist first. Writing a dangling id is the one outcome worth
    /// refusing: nothing would fail at the time, and the calendar would render unthemed for a
    /// reason no screen can explain. An absent *calendar* is a no-op instead, matching
    /// `archiveCalendar` and `restoreCalendar` — there is no row to point.
    public func assignVibe(vibeID: Int64?, toCalendar calendarID: Int64) async throws {
        guard calendarID > 0, let calendar = try calendarEntityBox.get(UInt64(calendarID)) else {
            return
        }
        let target = vibeID ?? 0
        if target > 0, try !vibeEntityBox.contains(UInt64(target)) {
            throw StorageError.vibeMissing(id: target)
        }
        calendar.vibeId = target
        try calendarEntityBox.put(calendar)
    }

    public func close() {
        store.close()
    }

    // MARK: - Vibe mapping

    /// One vibe by id, or `nil` when the id names nothing.
    ///
    /// Synchronous, so `vibeForCalendar` can reuse it without turning its own read into an
    /// `await` hop, and guarded on `id > 0` because `get` **throws** "Illegal ID value: 0" while
    /// `0` is exactly how "no vibe" is spelled above this layer.
    private func pinVibe(id: Int64) throws -> PinVibe? {
        guard id > 0, let row = try vibeEntityBox.get(UInt64(id)) else { return nil }
        return try pinVibe(row, colors: colors(ofVibe: id))
    }

    private func colors(ofVibe vibeID: Int64) throws -> [PPVibeColor] {
        try vibeColorEntityBox.query { PPVibeColor.vibeId == vibeID }
            .build()
            .find()
            .sorted { $0.id < $1.id }
    }

    private func pinVibe(_ row: PPVibe, colors: [PPVibeColor]) -> PinVibe {
        PinVibe(
            id: Int64(row.id),
            name: row.name,
            isFavorite: row.isFavorite,
            colors: colors.map { color in
                PinVibeColor(
                    id: Int64(color.id),
                    name: color.name,
                    role: color.role,
                    type: color.type,
                    value: color.value,
                    alpha: color.alpha
                )
            }
        )
    }
}
