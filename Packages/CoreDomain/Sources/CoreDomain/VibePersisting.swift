//
//  VibePersisting.swift
//  CoreDomain
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation

/// Vibe storage, seen from above.
///
/// Declared in the domain layer for the same reason as `CalendarPersisting`: the vibe
/// editor is a feature package, and a feature package must never import
/// `CorePersistence`. `ObjectBoxCalendarStorage` conforms on the other side of the edge.
///
/// Everything here **throws**. Every edit the editor makes persists immediately, so a
/// swallowed failure would leave the screen showing a color the store never accepted —
/// `try?` over any of these is a bug.
public protocol VibePersisting: Sendable {
    /// Every stored vibe, with its colors attached.
    func vibes() async throws -> [PinVibe]

    /// One vibe with its colors attached, or `nil` if it no longer exists.
    func vibe(id: Int64) async throws -> PinVibe?

    /// Saves the vibe and cascades its colors.
    ///
    /// The store assigns ids, so `id == 0` means "new". Colors absent from
    /// `vibe.colors` are deleted; colors with `id == 0` are inserted. Returns the vibe's
    /// id, which is the assigned one when the input was new.
    @discardableResult
    func saveVibe(_ vibe: PinVibe) async throws -> Int64

    /// Deletes the vibe **and** its colors. Colors are separate rows, so leaving them
    /// behind would accumulate orphans no screen can reach.
    func deleteVibe(id: Int64) async throws

    /// The vibe a calendar is currently painted with, or `nil` when it has none.
    func vibeForCalendar(calendarID: Int64) async throws -> PinVibe?

    /// Points a calendar at a vibe, or clears the assignment with `nil`.
    ///
    /// A calendar holds one vibe, so this replaces rather than appends;
    /// `nil` writes the "none" sentinel.
    func assignVibe(vibeID: Int64?, toCalendar calendarID: Int64) async throws
}
