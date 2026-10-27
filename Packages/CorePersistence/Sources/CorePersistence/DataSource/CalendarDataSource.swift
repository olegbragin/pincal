//
//  CalendarDataSource.swift
//  USkateAppV2
//
//  Created by Oleg Bragin on 15.02.2026.
//

public struct CalendarDataSource: Identifiable, Hashable, Sendable {
    public var id: Int64
    public var name: String
    public var year: Int
    public var numberOfColumns: Int
    public var isArchived: Bool
    /// The vibe this calendar is painted with, or `0` for none.
    ///
    /// Carried through the DTO for one reason: the `PinCalendar` a feature package sees is
    /// mapped from *this* struct, so a column left out here is invisible above the data edge no
    /// matter how carefully it is stored. It was omitted when the column was added, which is
    /// exactly the kind of gap that reads as "the store lost my vibe".
    ///
    /// Nothing in this package writes it from this field — `saveCalendar` deliberately carries
    /// the stored value through, because `assignVibe` is the only writer of the column.
    public var vibeId: Int64
    public var events: [EventDataSource]
    public var eventBatches: [EventBatchDataSource]

    public init(
        id: Int64 = 0,
        name: String,
        year: Int,
        numberOfColumns: Int,
        isArchived: Bool = false,
        vibeId: Int64 = 0,
        events: [EventDataSource] = [],
        eventBatches: [EventBatchDataSource] = []
    ) {
        self.id = id
        self.name = name
        self.year = year
        self.numberOfColumns = numberOfColumns
        self.isArchived = isArchived
        self.vibeId = vibeId
        self.events = events
        self.eventBatches = eventBatches
    }

    init?(_ dto: PPCalendar?) {
        guard let dto else { return nil }
        self.id = Int64(dto.id)
        self.name = dto.name
        self.year = dto.year
        self.numberOfColumns = dto.numberOfColumns
        self.isArchived = dto.isArchived
        self.vibeId = dto.vibeId
        self.eventBatches = dto.eventBatches.compactMap {
            EventBatchDataSource($0)
        }
        self.events = eventBatches.flatMap(\.events).isEmpty
            ? dto.events.compactMap { EventDataSource($0) }
            : eventBatches.flatMap(\.events)
    }
}

extension CalendarDataSource: Equatable {
    public static func == (lhs: CalendarDataSource, rhs: CalendarDataSource) -> Bool {
        // `vibeId` is part of the comparison because it is part of what a row *is*: two rows
        // that differ only by their assigned vibe are two different calendars to every screen
        // that draws a swatch. The event graph stays out for the reason it always has — it is
        // loaded separately and comparing it made every equality check a graph walk.
        lhs.id == rhs.id && lhs.name == rhs.name && lhs.year == rhs.year && lhs.numberOfColumns == rhs.numberOfColumns && lhs.isArchived == rhs.isArchived && lhs.vibeId == rhs.vibeId
    }
}
