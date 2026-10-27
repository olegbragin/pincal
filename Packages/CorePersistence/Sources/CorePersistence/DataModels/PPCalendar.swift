//
//  PPCalendar.swift
//  USkateAppV2
//
//  Created by Oleg Bragin on 15.02.2026.
//

import ObjectBox

class PPCalendar: Entity {
    var id: Id = 0
    var name: String = ""
    var year: Int = 0
    var numberOfColumns: Int = 0
    var isArchived: Bool = false
    /// The vibe this calendar is painted with, or `0` for none.
    ///
    /// A scalar rather than a `ToMany<PPVibe>` relation: a calendar holds exactly one vibe,
    /// so a relation could express "three vibes" and every reader would then have to pick
    /// one. The scalar makes the single-assignment rule structural rather than enforced by
    /// convention.
    var vibeId: Int64 = 0

    // objectbox: backlink = "calendars"
    var events: ToMany<PPEvent> = nil

    var eventBatches: ToMany<PPEventBatch> = nil

    init() {}

    init(
        id: Id = 0,
        name: String,
        year: Int,
        numberOfColumns: Int,
        isArchived: Bool = false,
        vibeId: Int64 = 0
    ) {
        if id > 0 {
            self.id = id
        }
        self.name = name
        self.year = year
        self.numberOfColumns = numberOfColumns
        self.isArchived = isArchived
        self.vibeId = vibeId
    }
}
