//
//  PPVibeColor.swift
//  PinCalApp
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import ObjectBox

/// One color belonging to a `PPVibe`, linked by the scalar `vibeId`.
///
/// The link is a scalar rather than a `ToMany` relation on `PPVibe` for a reason that
/// matters at this level: `saveVibe` rewrites a vibe's whole color list — insert,
/// update, delete — and doing that through a relation means `replace` + `applyToDb` over
/// a `ToMany`, which is exactly the sequence that once threw "Could not remove relation
/// data" in `saveCalendar` and silently emptied a batch. A scalar foreign key makes the
/// same edit three plain box operations inside one transaction.
///
/// `value` is raw bytes: UTF-8 of a hex string when `type` is `.hex`, image bytes when it
/// is `.image`. ObjectBox stores `Data` natively, so nothing here is base64 or a path.
///
/// `role` and `type` are `Int` rather than enums because a stored row may hold a value
/// this build has no case for; keeping the number is what lets an unknown role survive a
/// read and a write instead of failing the load.
class PPVibeColor: Entity {
    var id: Id = 0
    /// The owning `PPVibe`, or `0` for a row no vibe claims.
    var vibeId: Int64 = 0
    var name: String = ""
    var role: Int = 0
    var type: Int = 0
    var value = Data()
    var alpha: Int = 255

    init() {}

    init(
        id: Id = 0,
        vibeId: Int64 = 0,
        name: String,
        role: Int,
        type: Int,
        value: Data,
        alpha: Int = 255
    ) {
        if id > 0 {
            self.id = id
        }
        self.vibeId = vibeId
        self.name = name
        self.role = role
        self.type = type
        self.value = value
        self.alpha = alpha
    }
}
