//
//  PPVibe.swift
//  PinCalApp
//
//  Created by Oleg Bragin on 27.10.2026.
//

import ObjectBox

/// A user-editable vibe: a named collection of colors, one of which may be the favorite.
///
/// Its colors are **not** a `ToMany` relation. They are separate rows carrying
/// `PPVibeColor.vibeId`, which keeps the two entities flat: a vibe with fifteen colors is
/// one row plus fifteen rows, and deleting a vibe is a query rather than a relation walk
/// that can fail halfway. The trade is that nothing prevents an orphaned color —
/// `deleteVibe` is what removes them, deliberately, so the deletion is one visible step
/// in the storage layer instead of an implicit cascade nobody can find.
///
/// `isFavorite` lives here and nowhere else: a color cannot be a favorite on its own.
class PPVibe: Entity {
    var id: Id = 0
    var name: String = ""
    var isFavorite: Bool = false

    init() {}

    init(
        id: Id = 0,
        name: String,
        isFavorite: Bool = false
    ) {
        if id > 0 {
            self.id = id
        }
        self.name = name
        self.isFavorite = isFavorite
    }
}
