//
//  StorageError.swift
//  CorePersistence
//
//  Created by Oleg Bragin on 11.10.2026.
//

import Foundation

/// Failures this package raises in its own words.
///
/// Every other error reaching callers from here is an ObjectBox error, thrown straight through
/// and meaning whatever ObjectBox meant. That is fine for a transport failure — the layer above
/// only needs to know a write did not land — and useless for one this package decides itself.
///
/// A missing batch is that second kind. ObjectBox's `get` returns `nil` for "no such row", which
/// is a legitimate answer, so the question of whether a batch referenced by id *should* exist is
/// this package's to answer rather than ObjectBox's. It is answered by throwing: the caller was
/// handed a set that omits an existing row, and writing that set would destroy data that was
/// never asked to be destroyed.
///
/// Raw cases, deliberately — what to *say* about any of this belongs to whoever presents it.
public enum StorageError: Error, Equatable {
    /// A batch referenced by a non-zero id was not in storage.
    ///
    /// Distinct from a failed *lookup*: `get` throwing is ObjectBox's error and propagates as
    /// itself. This is `get` succeeding and answering "no such row", which for a row the caller
    /// said exists is a contradiction rather than an absence.
    case batchMissing(id: Int64)

    /// A calendar referenced by id was not in storage. See `batchMissing` for why this throws.
    case calendarMissing(id: Int64)

    /// A vibe referenced by a non-zero id was not in storage.
    ///
    /// Raised by `saveVibe` and by `assignVibe`, and both are the same contradiction the batch
    /// case describes: the caller named a row it says exists, and writing the rest of the graph
    /// around a row that is not there would either resurrect it with assumed content or point a
    /// calendar at nothing.
    case vibeMissing(id: Int64)

    /// A vibe color referenced by a non-zero id was not in storage.
    ///
    /// Separate from `vibeMissing` because the two mean different things to whoever reads the
    /// report: the vibe row is the thing the screen is named after, and a color is one of the
    /// rows inside it. Both are recorded under the `.storage` subject — see `pcRecord()`.
    case vibeColorMissing(id: Int64)
}

/// The only conformance this package makes on its own errors.
///
/// Every other type that adopts `PCError` belongs to a package above this one and is conformed in
/// the app target instead — see `PCError`.
extension StorageError: PCError {
    public func pcRecord() -> PCErrorRecord {
        switch self {
        case let .batchMissing(id):
            PCErrorRecord(
                subject: .batch(id: id),
                operation: "storage.saveCalendar",
                message: pcFallbackMessage
            )
        case let .calendarMissing(id):
            PCErrorRecord(
                subject: .calendar(id: id),
                operation: "storage.saveCalendar",
                message: pcFallbackMessage
            )
        case let .vibeMissing(id):
            // `.storage` rather than a new `.vibe(id:)` subject: the subject kind is stored as a
            // string in `PPErrorEntry` and switched over in two screens in the app target, so a
            // new case is a schema change to the diagnostics table rather than a detail of this
            // one. Reporting a vibe id as `.calendar(id:)` would be worse than not naming it at
            // all, because two unrelated failures would then appear to be about the same row.
            //
            // That leaves the message as the only field that can carry *which* vibe, so unlike
            // the two cases above it is written rather than taken from `pcFallbackMessage`: a row
            // saying `.storage` and "StorageError" would name neither the operation nor the row.
            PCErrorRecord(
                subject: .storage,
                operation: "storage.saveVibe",
                message: "A vibe referenced by id \(id) is missing."
            )
        case let .vibeColorMissing(id):
            PCErrorRecord(
                subject: .storage,
                operation: "storage.saveVibe",
                message: "A vibe color referenced by id \(id) is missing."
            )
        }
    }
}
