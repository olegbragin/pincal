//
//  PinVibe.swift
//  CoreDomain
//
//  Created by Oleg Bragin on 27.10.2026.
//

/// A user-editable named collection of colors.
///
/// Distinct from `PCVibe` (in `DSKit`), which is a *static* theme injected through the
/// environment and never persisted. This is the stored one: the user may add, rename,
/// recolor and delete these, and a calendar can point at one through
/// `PinCalendar.vibeId`. The two are not merged — a vibe the user cannot edit is a
/// different concept from a vibe the app ships with, and conflating them now would mean
/// the editor writes over a compile-time constant.
///
/// The colors travel with the vibe here even though storage keeps them in their own
/// rows: `colors` is the whole point of the type, and a caller that had to fetch them
/// separately would need the storage layer's shape, which is exactly what this
/// abstraction exists to hide.
public struct PinVibe: Identifiable, Hashable, Sendable {
    public var id: Int64
    public var name: String
    /// Only a vibe can be a favorite — a color inside one has no flag of its own.
    public var isFavorite: Bool
    public var colors: [PinVibeColor]

    public init(
        id: Int64 = 0,
        name: String,
        isFavorite: Bool = false,
        colors: [PinVibeColor] = []
    ) {
        self.id = id
        self.name = name
        self.isFavorite = isFavorite
        self.colors = colors
    }
}
